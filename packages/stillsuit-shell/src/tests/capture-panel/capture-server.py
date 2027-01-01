import json
import os
import selectors
import socket
import sys

listen_path, control_path, log_path = sys.argv[1:4]
state = {"type": "state", "phase": "idle", "actions": ["start"]}
refusal = ""
silent = False
clients = {}


def listen(path):
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(path)
    server.listen(8)
    return server


def encode(message):
    return json.dumps(message).encode() + b"\n"


def drop(connection):
    selector.unregister(connection)
    clients.pop(connection, None)
    connection.close()


def handle_command(connection, line):
    request = json.loads(line)
    with open(log_path, "a") as log:
        log.write(json.dumps(request, sort_keys=True) + "\n")
    if silent:
        return
    reply = {"type": "reply", "id": request.get("id"), "ok": refusal == ""}
    if refusal:
        reply["error"] = refusal
    connection.sendall(encode(reply))


def handle_control(line):
    global state, refusal, silent
    message = json.loads(line)
    if "state" in message:
        state = {"type": "state", **message["state"]}
        for connection in list(clients):
            connection.sendall(encode(state))
    if "raw" in message:
        for connection in list(clients):
            connection.sendall(message["raw"].encode() + b"\n")
    if message.get("drop"):
        for connection in list(clients):
            drop(connection)
    refusal = message.get("refuse", refusal)
    silent = message.get("silent", silent)


selector = selectors.DefaultSelector()
server, control = listen(listen_path), listen(control_path)
selector.register(server, selectors.EVENT_READ)
selector.register(control, selectors.EVENT_READ)
while True:
    for key, _ in selector.select():
        if key.fileobj is server:
            connection, _ = server.accept()
            clients[connection] = b""
            selector.register(connection, selectors.EVENT_READ)
            connection.sendall(encode(state))
        elif key.fileobj is control:
            connection, _ = control.accept()
            with connection, connection.makefile() as lines:
                for line in lines:
                    handle_control(line)
                    connection.sendall(b"ok\n")
        elif key.fileobj in clients:
            connection = key.fileobj
            chunk = connection.recv(65536)
            if not chunk:
                drop(connection)
                continue
            *lines, clients[connection] = (clients[connection] + chunk).split(b"\n")
            for line in lines:
                handle_command(connection, line)
