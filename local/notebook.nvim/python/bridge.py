"""JSON-lines transport between Neovim and a local Jupyter kernel.

Only this process owns the kernel. stdin accepts execute, interrupt, restart,
and shutdown requests; stdout contains protocol events, never kernel logs.
"""

from __future__ import annotations

import argparse
import json
import os
import queue
import signal
import subprocess
import sys
import threading
from pathlib import Path
from typing import Any


def emit(event: str, **fields: Any) -> None:
    print(json.dumps({"event": event, **fields}, default=str), flush=True)


def read_commands(commands: queue.Queue[dict[str, Any]]) -> None:
    try:
        for line in sys.stdin:
            try:
                command = json.loads(line)
                if not isinstance(command, dict):
                    raise TypeError("request must be a JSON object")
            except (ValueError, TypeError) as exc:
                commands.put({"op": "invalid", "message": str(exc)})
                continue
            commands.put(command)
    finally:
        commands.put({"op": "shutdown"})


def run(
    kernel: str, cwd: str, timeout: float, kernel_python: str | None = None
) -> None:
    from jupyter_client import KernelManager

    commands: queue.Queue[dict[str, Any]] = queue.Queue(maxsize=256)
    threading.Thread(target=read_commands, args=(commands,), daemon=True).start()
    manager = KernelManager(kernel_name=kernel)
    client = None
    active: dict[str, Any] | None = None
    try:
        if "ipykernel_launcher" in manager.kernel_spec.argv:
            # Notebook figures must be MIME output, not separate GUI windows.
            env = dict(manager.kernel_spec.env)
            env.setdefault("MPLBACKEND", "module://matplotlib_inline.backend_inline")
            manager.kernel_spec.env = env
        if kernel_python and manager.kernel_spec.language.lower() == "python":
            # Keep the venv executable path; resolving its symlink loses the venv.
            interpreter = str(Path(kernel_python).expanduser().absolute())
            checked = subprocess.run(
                [interpreter, "-c", "import ipykernel"],
                capture_output=True,
                text=True,
                timeout=10,
                check=False,
            )
            if checked.returncode:
                raise RuntimeError(
                    f"Selected Python {interpreter} needs ipykernel. "
                    f"Install it with: {interpreter} -m pip install ipykernel"
                )
            manager.kernel_spec.argv[0] = interpreter
            env = dict(manager.kernel_spec.env)
            venv = str(Path(interpreter).parent.parent)
            env.update(
                VIRTUAL_ENV=venv,
                PATH=str(Path(interpreter).parent)
                + os.pathsep
                + os.environ.get("PATH", ""),
            )
            manager.kernel_spec.env = env
        interpreter = manager.format_kernel_cmd()[0]
        manager.start_kernel(
            cwd=cwd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
        )
        client = manager.blocking_client()
        client.start_channels()
        client.wait_for_ready(timeout=timeout)
        emit(
            "ready",
            kernel=kernel,
            python=interpreter,
            pid=getattr(manager.provisioner, "pid", None),
        )
        while True:
            try:
                command = commands.get(timeout=0.02)
            except queue.Empty:
                command = None
            if command is not None:
                op = command.get("op")
                if op == "shutdown":
                    break
                if op == "execute":
                    request_id, code = command.get("id"), command.get("code")
                    if (
                        active
                        or not isinstance(request_id, str)
                        or not isinstance(code, str)
                    ):
                        emit(
                            "error",
                            id=request_id,
                            message="kernel is busy or execute request is invalid",
                        )
                    else:
                        msg_id = client.execute(
                            code, allow_stdin=False, stop_on_error=True
                        )
                        active = {"id": request_id, "msg_id": msg_id}
                        emit("started", id=request_id)
                elif op == "interrupt":
                    manager.interrupt_kernel()
                elif op == "restart":
                    if active:
                        emit("cancelled", id=active["id"])
                    active = None
                    manager.restart_kernel(now=True)
                    client.wait_for_ready(timeout=timeout)
                    emit(
                        "ready",
                        kernel=kernel,
                        python=interpreter,
                        restarted=True,
                        pid=getattr(manager.provisioner, "pid", None),
                    )
                elif op == "invalid":
                    emit("error", message=command["message"])
                else:
                    emit("error", message=f"unknown operation: {op}")
            if not manager.is_alive():
                raise RuntimeError("Jupyter kernel exited unexpectedly")
            try:
                message = client.get_iopub_msg(timeout=0.02)
            except queue.Empty:
                continue
            if (
                not active
                or message.get("parent_header", {}).get("msg_id") != active["msg_id"]
            ):
                continue
            kind, content = message["msg_type"], message["content"]
            request_id = active["id"]
            if kind == "status" and content.get("execution_state") == "idle":
                emit("done", id=request_id)
                active = None
            elif kind in {
                "execute_input",
                "stream",
                "display_data",
                "execute_result",
                "error",
                "clear_output",
                "update_display_data",
            }:
                emit("message", id=request_id, type=kind, content=content)
            # Drain shell replies so long sessions do not accumulate them.
            try:
                client.get_shell_msg(timeout=0)
            except queue.Empty:
                pass
    finally:
        try:
            if manager.has_kernel:
                manager.shutdown_kernel(now=True)
        finally:
            if client is not None:
                client.stop_channels()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--kernel", default="python3")
    parser.add_argument("--cwd", required=True)
    parser.add_argument("--timeout", type=float, default=30)
    parser.add_argument("--kernel-python")
    args = parser.parse_args()

    def terminate(_signum: int, _frame: Any) -> None:
        # Run the ownership cleanup even when Neovim stops this process.
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, terminate)
    try:
        run(args.kernel, args.cwd, args.timeout, args.kernel_python)
    except KeyboardInterrupt:
        return 0
    except Exception as exc:  # noqa: BLE001 - process boundary reports failure to Lua.
        emit("fatal", message=f"{type(exc).__name__}: {exc}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
