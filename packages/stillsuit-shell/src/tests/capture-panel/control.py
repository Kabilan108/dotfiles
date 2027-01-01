import socket
import sys

with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
    client.connect(sys.argv[1])
    client.sendall(sys.argv[2].encode() + b"\n")
    client.shutdown(socket.SHUT_WR)
    if client.recv(16) != b"ok\n":
        sys.exit("the fake capture service refused a control message")
