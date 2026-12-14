# Sourced by the comms-app test scripts (#271).
# free_port prints a TCP port the OS says is free now.
# Small race: another process could take it before we bind.
# The callers' wait loops cope with a slow start.
free_port() {
  python3 -I -c 'import socket
s=socket.socket()
s.bind(("127.0.0.1",0))
print(s.getsockname()[1])'
}
