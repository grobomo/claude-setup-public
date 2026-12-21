"""waitsock (#1792): exit 0 once a Unix socket accepts, 1 after 10 s."""
import socket, sys, threading

w = threading.Event()
for _ in range(100):
    s = socket.socket(socket.AF_UNIX)
    try:
        s.connect(sys.argv[1])
        sys.exit(0)
    except OSError:
        w.wait(0.1)
    finally:
        s.close()
sys.exit(1)
