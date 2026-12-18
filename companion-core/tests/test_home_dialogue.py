"""No external services or real credentials are used here."""

import unittest
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, patch

from tools import home_dialogue as home


class SharedDialogueTests(unittest.IsolatedAsyncioTestCase):
    async def test_connected_primary_never_spends_backup_quota(self):
        with patch.object(home, "primary", return_value='["天快黑了。", "开灯吧。"]'), \
                patch.object(home, "backup") as backup:
            self.assertEqual(await home.generate("window", "gold"), ["天快黑了。", "开灯吧。"])
            backup.assert_not_called()

    async def test_malformed_text_keeps_local_lines(self):
        with patch.object(home, "primary", return_value="invalid"), \
                patch.object(home, "backup") as backup:
            self.assertEqual(await home.generate("window", "day"), [])
            backup.assert_not_called()
        for value in ['["a"]', '["a",null]', '["a","https://bad"]', '["a","sk_test"]']:
            self.assertEqual(home.lines(value), [])

    async def test_backup_only_gets_static_context(self):
        with patch.object(home, "primary", side_effect=TimeoutError("private data")), \
                patch.object(home, "backup", return_value='["给你。","好香！"]') as backup:
            self.assertEqual(await home.generate("tea", "night"), ["给你。", "好香！"])
            backup.assert_awaited_once_with(home.PERIODS["night"] + "。" + home.ACTIVITIES["tea"])

    async def test_no_service_and_unrecognized_activity(self):
        with patch.object(home, "primary", side_effect=OSError) as primary, \
                patch.object(home, "backup", side_effect=OSError) as backup:
            self.assertEqual(await home.generate("chat log", "night"), [])
            self.assertEqual(await home.generate("meal", "private"), [])
            primary.assert_not_called()
            backup.assert_not_called()
            self.assertEqual(await home.generate("meal", "day"), [])
            backup.assert_awaited_once()

    async def test_backup_destination_and_redirects(self):
        client = MagicMock()
        response = client.post.return_value.__aenter__.return_value
        response.status = 200
        response.json = AsyncMock(return_value={"choices": [{"message": {"content": "reply"}}]})
        with patch.dict(home.os.environ, {"LOCALAPPDATA": "test"}), \
                patch.object(Path, "read_bytes", return_value=b"mock"), \
                patch.object(home, "_dpapi_unprotect", return_value=b"test-token"), \
                patch.object(home, "ClientSession") as session:
            session.return_value.__aenter__.return_value = client
            self.assertEqual(await home.backup("day"), "reply")
            self.assertIs(session.call_args.kwargs["trust_env"], False)
            self.assertTrue(client.post.call_args.kwargs["headers"]["x-opencode-session"])
            self.assertEqual(client.post.call_args.kwargs["json"]["model"],"deepseek-v4.1-flash")
            self.assertEqual(client.post.call_args.args[0], "https://opencode.ai/zen/go/v1/chat/completions")
            self.assertIs(client.post.call_args.kwargs["allow_redirects"], False)
            self.assertNotIn("test-token", str(client.post.call_args.kwargs["json"]))
            response.status = 302
            self.assertEqual(await home.backup("day"), "")
