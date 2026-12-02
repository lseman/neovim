"""Protocol ordering and burst draining without a kernel dependency."""

import importlib.util
import queue
import sys
import types
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "bridge",
    Path(__file__).resolve().parents[2] / "local/notebook.nvim/python/bridge.py",
)
bridge = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bridge)


class BridgeTest(unittest.TestCase):
    def exercise(self, idle_first=False, status="ok", burst=1, forget=False):
        events, commands = [], []
        reply_content = {"status": status, "execution_count": 7}
        if status == "error":
            reply_content.update(ename="Failure", evalue="shell error", traceback=[])

        def message(kind, content, parent="request"):
            return {
                "msg_type": kind,
                "content": content,
                "parent_header": {"msg_id": parent},
            }

        class Client:
            def __init__(self):
                self.outputs = queue.Queue()
                self.shell = queue.Queue()
                self.polls = 0
                self.stopped = False

            def start_channels(self):
                pass

            def wait_for_ready(self, **kwargs):
                pass

            def stop_channels(self):
                self.stopped = True

            def execute(self, code, **kwargs):
                self.shell.put(
                    message("execute_reply", {"status": "error"}, "unrelated")
                )
                for _ in range(burst):
                    self.outputs.put(message("stream", {"name": "stdout", "text": "x"}))
                self.outputs.put(message("status", {"execution_state": "idle"}))
                return "request"

            def get_shell_msg(self, **kwargs):
                # Force the two independent channel arrival orders.
                if not hasattr(self, "replied") and (not idle_first or self.polls >= 2):
                    self.replied = True
                    self.shell.put(message("execute_reply", reply_content))
                return self.shell.get_nowait()

            def get_iopub_msg(self, **kwargs):
                if forget and self.polls == 1:
                    raise queue.Empty
                return self.outputs.get_nowait()

        client = Client()

        class Manager:
            kernel_spec = types.SimpleNamespace(
                argv=["fake-kernel"], env={}, language="fake"
            )
            provisioner = types.SimpleNamespace(pid=1)
            has_kernel = True

            def __init__(self, **kwargs):
                self.closed = False

            def format_kernel_cmd(self):
                return ["fake-kernel"]

            def start_kernel(self, **kwargs):
                pass

            def blocking_client(self):
                return client

            def shutdown_kernel(self, **kwargs):
                self.closed = True

            def is_alive(self):
                client.polls += 1
                if client.polls > 10:
                    raise AssertionError("bridge did not complete or drain its burst")
                return True

        def seed(inbox):
            commands.append(inbox)
            inbox.put({"op": "execute", "id": "cell", "code": "pass"})
            if forget:
                inbox.put({"op": "forget", "ids": ["cell"]})

        def emit(event, **fields):
            events.append({"event": event, **fields})
            if event == "done":
                self.assertEqual(
                    len([e for e in events if e["event"] == "message"]),
                    0 if forget else burst,
                )
                self.assertTrue(client.outputs.empty(), "done must follow IOPub idle")
                self.assertTrue(client.replied, "done must follow execute_reply")
                commands[0].put({"op": "shutdown"})

        class Thread:
            def __init__(self, target, args, **kwargs):
                self.call = lambda: seed(*args)

            def start(self):
                self.call()

        with (
            patch.dict(
                sys.modules, jupyter_client=types.SimpleNamespace(KernelManager=Manager)
            ),
            patch.object(bridge.threading, "Thread", Thread),
            patch.object(bridge, "emit", emit),
        ):
            bridge.run("fake", ".", 1)
        done = [e for e in events if e["event"] == "done"]
        self.assertEqual(
            done, [{"event": "done", "id": "cell", "content": reply_content}]
        )
        self.assertTrue(client.stopped)

    def test_shell_before_idle(self):
        self.exercise()

    def test_idle_before_shell(self):
        self.exercise(idle_first=True)

    def test_shell_error(self):
        self.exercise(status="error")

    def test_aborted(self):
        self.exercise(status="aborted")

    def test_burst(self):
        self.exercise(burst=130)

    def test_forget_active_output_still_completes(self):
        self.exercise(forget=True)


if __name__ == "__main__":
    unittest.main()
