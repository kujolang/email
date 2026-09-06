#!/usr/bin/env python3
"""Bounded loopback load driver for Kujo Email API and inbound SMTP."""

import concurrent.futures
import http.client
import json
import os
import smtplib
import ssl
import statistics
import subprocess
import sys
import threading
import time
from pathlib import Path


LOAD_TIMEOUT_SECONDS = int(os.environ.get("KUJO_EMAIL_LOAD_TIMEOUT_SECONDS", "60"))
if LOAD_TIMEOUT_SECONDS < 1 or LOAD_TIMEOUT_SECONDS > 300:
    raise SystemExit("KUJO_EMAIL_LOAD_TIMEOUT_SECONDS must be 1..300")


def percentile(values, percent):
    ordered = sorted(values)
    index = max(0, min(len(ordered) - 1, (len(ordered) * percent + 99) // 100 - 1))
    return round(ordered[index], 3)


def rss_sampler(pid, stopped, samples):
    while not stopped.is_set():
        try:
            value = subprocess.check_output(
                ["ps", "-o", "rss=", "-p", str(pid)], text=True, stderr=subprocess.DEVNULL
            ).strip()
            if value:
                samples.append(int(value))
        except (OSError, subprocess.SubprocessError, ValueError):
            pass
        stopped.wait(0.02)


def retry(action):
    last_error = None
    for _ in range(600):
        try:
            return action()
        except (ConnectionRefusedError, ConnectionResetError, OSError) as error:
            last_error = error
            time.sleep(0.025)
    raise RuntimeError(f"service did not become ready: {last_error}")


def api_request(port, certificate, credential, index):
    body = json.dumps(
        {
            "kind": "transactional",
            "from": "billing@example.com",
            "to": [f"load-{index}@destination-{index % 8}.example.net"],
            "subject": f"Load fixture {index}",
            "text": "bounded API benchmark body",
        },
        separators=(",", ":"),
    ).encode()

    def execute():
        context = ssl.create_default_context(cafile=certificate)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        client = http.client.HTTPSConnection(
            "localhost", port, context=context, timeout=LOAD_TIMEOUT_SECONDS
        )
        started = time.perf_counter()
        client.request(
            "POST",
            "/v1/messages",
            body=body,
            headers={
                "Authorization": f"Bearer {credential}",
                "Content-Type": "application/json",
                "Idempotency-Key": f"load-api-{index}",
                "X-Request-Id": f"load-api-request-{index}",
            },
        )
        response = client.getresponse()
        payload = response.read()
        elapsed_ms = (time.perf_counter() - started) * 1000
        client.close()
        parsed = json.loads(payload)
        result = parsed.get("data", {}).get("result", {})
        accepted = response.status == 202 or (
            response.status == 200 and result.get("idempotent_replay") is True
        )
        if not accepted or not parsed.get("ok"):
            raise RuntimeError(f"API request {index} failed: {response.status} {payload[:300]!r}")
        return elapsed_ms

    return retry(execute)


def smtp_request(port, certificate, index):
    message = (
        "Date: Sat, 05 Sep 2026 00:00:00 +0000\r\n"
        f"From: sender-{index}@remote.test\r\n"
        f"To: user-{index}@example.com\r\n"
        f"Subject: SMTP load fixture {index}\r\n"
        "MIME-Version: 1.0\r\n"
        "Content-Type: text/plain; charset=UTF-8\r\n"
        "Content-Transfer-Encoding: 7bit\r\n"
        "\r\n"
        "bounded SMTP benchmark body\r\n"
    )

    def execute():
        context = ssl.create_default_context(cafile=certificate)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        started = time.perf_counter()
        client = smtplib.SMTP("localhost", port, timeout=LOAD_TIMEOUT_SECONDS)
        assert client.ehlo(f"load-{index}.remote.test")[0] == 250
        assert client.starttls(context=context)[0] == 220
        assert client.ehlo(f"load-{index}.remote.test")[0] == 250
        refused = client.sendmail(
            f"sender-{index}@remote.test", [f"user-{index}@example.com"], message
        )
        assert refused == {}
        client.quit()
        return (time.perf_counter() - started) * 1000

    return retry(execute)


def main():
    if len(sys.argv) not in (8, 9):
        raise SystemExit(
            "usage: load_client.py api|smtp PORT CERT COUNT CONCURRENCY SERVER_PID OUTPUT [CREDENTIAL]"
        )
    mode = sys.argv[1]
    port = int(sys.argv[2])
    certificate = sys.argv[3]
    count = int(sys.argv[4])
    concurrency = int(sys.argv[5])
    server_pid = int(sys.argv[6])
    output = Path(sys.argv[7])
    credential = sys.argv[8] if len(sys.argv) == 9 else ""
    if mode not in {"api", "smtp"} or count < 1 or count > 1000 or concurrency < 1 or concurrency > 128:
        raise SystemExit("invalid bounded load configuration")
    if mode == "api" and not credential:
        raise SystemExit("API credential required")

    stopped = threading.Event()
    rss_samples = []
    sampler = threading.Thread(target=rss_sampler, args=(server_pid, stopped, rss_samples), daemon=True)
    sampler.start()
    started = time.perf_counter()
    worker = (
        (lambda index: api_request(port, certificate, credential, index))
        if mode == "api"
        else (lambda index: smtp_request(port, certificate, index))
    )
    errors = []
    latencies = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=concurrency) as executor:
        futures = [executor.submit(worker, index) for index in range(count)]
        for future in concurrent.futures.as_completed(futures):
            try:
                latencies.append(future.result())
            except BaseException as error:
                errors.append(repr(error))
    duration = time.perf_counter() - started
    stopped.set()
    sampler.join(timeout=2)
    result = {
        "schema": "dev.kujolang.email.load-client.v1",
        "mode": mode,
        "connections": count,
        "concurrency": concurrency,
        "completed": len(latencies),
        "errors": len(errors),
        "duration_ms": round(duration * 1000, 3),
        "throughput_per_second": round(len(latencies) / duration, 3),
        "latency_ms": {
            "min": round(min(latencies), 3) if latencies else 0,
            "p50": percentile(latencies, 50) if latencies else 0,
            "p95": percentile(latencies, 95) if latencies else 0,
            "p99": percentile(latencies, 99) if latencies else 0,
            "max": round(max(latencies), 3) if latencies else 0,
            "mean": round(statistics.fmean(latencies), 3) if latencies else 0,
        },
        "peak_server_rss_kib": max(rss_samples, default=0),
        "environment": {
            "platform": sys.platform,
            "machine": os.uname().machine,
            "logical_cpus": os.cpu_count(),
            "python": sys.version.split()[0],
        },
        "error_samples": errors[:3],
    }
    output.write_text(json.dumps(result, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps(result, sort_keys=True))
    if errors or len(latencies) != count:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
