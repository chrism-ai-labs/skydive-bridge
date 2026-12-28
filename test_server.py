import asyncio
import base64
import subprocess
import hashlib
import json
from pathlib import Path
import tempfile
import threading
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import server


class BridgeTests(unittest.TestCase):
    def setUp(self):
        options = patch.multiple(server, HOST="my-mac", ACTIONS=True, COPY=False)
        options.start()
        self.addCleanup(options.stop)
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        override = patch.object(server, "ROOT", Path(directory.name))
        override.start()
        self.addCleanup(override.stop)

    def test_data_does_not_change_ssh_command_or_swift(self):
        prompt = 'Never run this. "))\n$(example)\n💡'
        response = SimpleNamespace(returncode=0, stdout=b'{"state":"replied","reference":"123abc4567"}')
        with patch("server.session_process", return_value=response) as call, patch("server.secrets.token_hex",return_value="123abc4567"):
            self.assertEqual(asyncio.run(server.ask_skydive(prompt))["state"], "replied")
            swift = call.call_args.args[0]
            self.assertNotIn("example", " ".join(server.command(server.HOST, session=True)))
            self.assertNotIn(prompt.encode(), swift)
            payload = swift.split(b'base64Encoded: "')[1].split(b'"')[0]
            self.assertEqual(json.loads(base64.b64decode(payload))["prompt"], prompt.replace("\n", " "))

    def test_no_implicit_copy(self):
        with patch("server.run") as run:
            server.finder_latest_download()
            run.assert_called_once_with("finder", copy=False)

    def test_challenge_and_collect(self):
        with patch("server.run") as run:
            asyncio.run(server.latest_download())
            reference = run.call_args.kwargs["reference"]
            self.assertRegex(reference, r"^[a-f0-9]{10}$")
            server.collect_latest(reference)
            run.assert_called_with("collect", copy=False, reference=reference)
            with self.assertRaises(ValueError):
                server.collect_latest("")

    def test_transport_is_configuration_only(self):
        for host in ["-Ffile", "alice@host", "host;true", "host withspace", "x\ny"]:
            with self.assertRaises(ValueError):
                server.command(host)
        with patch.object(server.sys, "platform", "darwin"):
            self.assertEqual(server.command(""), ["/usr/bin/swift", "-"])
            self.assertEqual(server.command("", True)[:2], ["/bin/bash", "-c"])
        with patch.object(server.sys, "platform", "linux"), self.assertRaises(RuntimeError):
            server.command("")
        self.assertIn("-oStrictHostKeyChecking=yes", server.command("my-mac"))

    def test_access_is_opt_in(self):
        with patch("server.subprocess.run") as call:
            with patch.object(server, "ACTIONS", False), self.assertRaisesRegex(RuntimeError,"disabled"):
                asyncio.run(server.ask_skydive("Show Calculator"))
            with self.assertRaisesRegex(RuntimeError, "ALLOW_COPY"):
                server.finder_latest_download(copy_to_client=True)
            call.assert_not_called()

    def test_bad_input(self):
        for prompt in ["", "  ", "a" * 1201, "a\x00b"]:
            with self.assertRaises(ValueError):
                asyncio.run(server.ask_skydive(prompt))

    def test_uncertain_delivery_carries_reference_and_never_retries(self):
        faults = [subprocess.TimeoutExpired("ssh", 105), OSError("disconnected")]
        for exc in faults:
            with patch("server.subprocess.run", side_effect=exc) as call:
                with self.assertRaisesRegex(RuntimeError, "Reference [a-f0-9]{10}"):
                    asyncio.run(server.ask_skydive("Show Calculator"))
                self.assertEqual(call.call_count, 1)
        for reply in [b"", b"{}", b'{"base64":"YWJj"}', b'{"error":"Mac locked"}']:
            with patch("server.subprocess.run", return_value=SimpleNamespace(returncode=0, stdout=reply)) as call:
                with self.assertRaisesRegex(RuntimeError, "Reference [a-f0-9]{10}"):
                    asyncio.run(server.latest_download())
                self.assertEqual(call.call_count, 1)

    def test_reply_uses_same_instruction_and_never_starts(self):
        with patch("server.run") as run:
            server.skydive_reply("Show\nCalculator", "123abc4567")
            run.assert_called_once_with("reply", "Show Calculator", reference="123abc4567")
            with self.assertRaises(ValueError):
                server.skydive_reply("Show Calculator", "bad")

    def test_private_copy(self):
        data = b"sample data"
        def result(name):
            return dict(name=name, size=len(data), sha256=hashlib.sha256(data).hexdigest(),
                        base64=base64.b64encode(data).decode())
        for name in ["../escape", "/absolute", ".", ".hidden"]:
            with self.assertRaises(ValueError):
                server.receive(result(name))
        with self.assertRaises(ValueError):
            server.receive(dict(result("sample"), sha256="wrong"))
        with self.assertRaises(ValueError):
            server.receive(dict(result("sample"), size=0))
        saved = server.receive(result("sample"))
        self.assertNotIn("base64", saved)
        path = Path(saved["local_copy"])
        self.assertEqual(path.read_bytes(), data)
        self.assertEqual(path.parent.stat().st_mode & 0o777, 0o700)
        self.assertNotEqual(server.receive(result("sample"))["local_copy"], str(path))

    def test_stop_or_cancellation_reaches_in_progress_session(self):
        def fake_session(command, *, stdin, **kwargs):
            self.assertEqual(command, server.command(server.HOST, session=True))
            stdin.settimeout(2)
            with stdin.makefile("rb") as source:
                self.assertIn(b"import Cocoa", base64.b64decode(source.readline()))
                ready.set()
                if source.readline() in (b"stop\n", b""):
                    stopped.set()
            return SimpleNamespace(returncode=0, stdout=b'{"error":"Cancelled"}')

        async def exercise(cancel_client):
            task = asyncio.create_task(server.ask_skydive("Show Calculator"))
            self.assertTrue(await asyncio.to_thread(ready.wait, 2))
            if cancel_client:
                task.cancel()
                with self.assertRaises(asyncio.CancelledError):
                    await task
            else:
                self.assertTrue(server.stop_skydive()["cancellation_requested"])
                with self.assertRaisesRegex(RuntimeError, "Cancelled"):
                    await task
            self.assertTrue(await asyncio.to_thread(stopped.wait, 2))

        for cancel_client in [False, True]:
            ready, stopped = threading.Event(), threading.Event()
            with patch("server.subprocess.run", side_effect=fake_session) as call:
                asyncio.run(exercise(cancel_client))
                self.assertEqual(call.call_count, 1)
                self.assertFalse(list(server.ROOT.glob("active-*")))

    def test_busy_and_stop(self):
        with (server.ROOT / "lock").open("a") as lock:
            server.fcntl.flock(lock, server.fcntl.LOCK_EX)
            with self.assertRaisesRegex(RuntimeError, "busy"):
                asyncio.run(server.latest_download())
            with patch("server.subprocess.run",return_value=SimpleNamespace(returncode=0,stdout=b"{}")):
                self.assertEqual(server.stop_skydive(), {})


if __name__ == "__main__":
    unittest.main()
