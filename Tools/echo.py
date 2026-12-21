"""Run on an authorized, firewalled IPv4 LAN host."""
import argparse
import ipaddress
import socket

parser = argparse.ArgumentParser()
parser.add_argument("bind", type=ipaddress.IPv4Address)
parser.add_argument("client", type=ipaddress.IPv4Address)
parser.add_argument("--port", type=int, default=7070)
args = parser.parse_args()
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as server:
    server.bind((str(args.bind), args.port))
    while True:
        payload, peer = server.recvfrom(2048)
        if peer[0] == str(args.client) and len(payload) == 96:
            server.sendto(payload, peer)
