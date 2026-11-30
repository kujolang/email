"""Validate the unchanged wire schema using its declared JSON Schema draft."""

import json
from pathlib import Path
import unittest

from jsonschema import Draft202012Validator


class MessageSubmitSchemaTest(unittest.TestCase):
    def test_message_submission(self):
        schema_path = Path(__file__).resolve().parents[1] / "schemas/message-submit.schema.json"
        schema = json.loads(schema_path.read_text(encoding="utf-8"))
        Draft202012Validator.check_schema(schema)
        validator = Draft202012Validator(schema)
        payload = {
            "kind": "transactional",
            "from": "a@example.com",
            "to": ["b@example.com"],
            "subject": "Receipt",
        }
        inline_attachment = {
            "filename": "receipt.txt",
            "content_type": "text/plain",
            "content_base64": "eA==",
        }
        upload_attachment = {"upload_id": "em_upload_0123456789abcdef01234567"}
        for valid_fields in (
            {"text": "plain", "html": "<p>html</p>"},
            {"html": "<p>html</p>"},
            {"text": "plain", "attachments": [inline_attachment, upload_attachment]},
        ):
            with self.subTest(valid_fields=valid_fields):
                validator.validate(payload | valid_fields)

        for invalid_fields in (
            {},
            {"text": "plain", "tags": {str(index): "" for index in range(33)}},
            {"text": "plain", "metadata": {"": ""}},
            {"text": "plain", "attachments": [inline_attachment | upload_attachment]},
        ):
            with self.subTest(invalid_fields=invalid_fields):
                self.assertFalse(validator.is_valid(payload | invalid_fields))


if __name__ == "__main__":
    unittest.main()
