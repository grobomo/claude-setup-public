import json, os, re, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "..", "..", "modules", "hub", "contract", "hub-api.json")
PRIM = {"string", "integer", "boolean", "object", "array"}


def refs(node):
    if isinstance(node, dict):
        if "$ref" in node:
            yield node["$ref"]
        for v in node.values():
            yield from refs(v)
    elif isinstance(node, list):
        for v in node:
            yield from refs(v)


class T(unittest.TestCase):
    def setUp(self):
        with open(PATH) as f:
            self.c = json.load(f)

    def test_version_is_positive_int(self):
        self.assertIsInstance(self.c["version"], int)
        self.assertGreaterEqual(self.c["version"], 1)

    def test_types_are_strict_objects(self):
        for n, t in self.c["types"].items():
            self.assertEqual(t["type"], "object", n)
            self.assertIs(t["additionalProperties"], False, n)
            for k in t["required"]:
                self.assertIn(k, t["properties"], n)
            for k, p in t["properties"].items():
                self.assertIn(p["type"], PRIM, n + "." + k)

    def test_refs_resolve(self):
        for r in refs(self.c):
            self.assertIn(r, self.c["types"])
        for rt in self.c["routes"]:
            for k in ("request", "response"):
                if rt[k] is not None:
                    self.assertIn(rt[k], self.c["types"])

    def test_routes_shape_and_unique(self):
        seen = set()
        for rt in self.c["routes"]:
            self.assertIn(rt["method"], ("GET", "POST"))
            self.assertTrue(rt["path"].startswith("/"))
            key = (rt["method"], rt["path"])
            self.assertNotIn(key, seen)
            seen.add(key)
            self.assertIn(rt["status"], (200, 201))
            if rt["method"] == "GET":
                self.assertIsNone(rt["request"])
                self.assertIsNone(rt["event"])
            if rt["event"] is not None:
                self.assertRegex(rt["event"], r"^[a-z]+\.[a-z]+$")

    def test_plan_routes_present(self):
        have = {m + " " + p for m, p in ((r["method"], r["path"]) for r in self.c["routes"])}
        for want in ["POST /tasks", "GET /tasks/{id}", "POST /tasks/{id}/claim",
                     "POST /leases/{id}/heartbeat", "POST /leases/{id}/complete",
                     "POST /leases/{id}/release", "POST /deadlines", "GET /deadlines",
                     "POST /deadlines/{id}/fire", "POST /pain", "GET /cases",
                     "POST /cases/{id}/close", "POST /messages", "GET /messages",
                     "POST /verdicts", "GET /verdicts", "POST /journal", "GET /journal",
                     "GET /events", "GET /health", "GET /time", "POST /_expire",
                     "POST /_test/advance", "POST /_test/reset"]:
            self.assertIn(want, have)

    def test_every_write_has_event_except_internal(self):
        for rt in self.c["routes"]:
            if rt["method"] == "POST" and not rt["path"].startswith("/_"):
                self.assertIsNotNone(rt["event"], rt["path"])

    def test_test_routes_flagged(self):
        for rt in self.c["routes"]:
            self.assertEqual(bool(rt.get("test_only")), rt["path"].startswith("/_test/"))

    def test_error_codes(self):
        for k, v in self.c["error_codes"].items():
            self.assertRegex(k, r"^[a-z_]+$")
            self.assertTrue(400 <= v <= 599)
        self.assertIn("unknown_field", self.c["error_codes"])

    def test_public_routes_exist(self):
        have = {r["method"] + " " + r["path"] for r in self.c["routes"]}
        for p in self.c["public_routes"]:
            self.assertIn(p, have)

    def test_readme_documents_clock_file(self):
        with open(os.path.join(HERE, "..", "..", "modules", "hub", "README.md")) as f:
            t = f.read()
        self.assertIn("HUB_CLOCK_FILE", t)
        self.assertIn("one integer", t)


if __name__ == "__main__":
    unittest.main()
