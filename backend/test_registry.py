import copy
import unittest
from unittest.mock import MagicMock, patch
from urllib.error import HTTPError

from src.main import commit, main, Rejected

FAMILY = {"a": "Kago", "b": "Dineo", "c": "Thabo"}


def animal():
    return dict(id="1"*24, mutation="a"*24, base="", kind="animal", rev=1,
                author="a", time="", data=dict(tag="BW-104", owner="a", colour="",
                sex="Female", status="Active", estimated="no", birth="", breed="",
                dam="", sire="", notes="", photo=""))


def change(row, kind="transfer", actor="a", mutation="b", **fields):
    return {**row, "rev": row["rev"] + 1, "base": row["mutation"], "kind": kind,
            "mutation": mutation*24, "author": actor, "data": {**row["data"], **fields}}


class Store:
    def __init__(self):
        self.rows = {}
        self.racer = None

    def get(self, key):
        return self.rows.get(key)

    def photo_exists(self, _):
        return False

    def append(self, row):
        key = row["id"] + "-" + str(row["rev"])
        if self.racer:
            self.rows[key] = self.racer
            raise HTTPError("", 409, "", {}, None)
        if key in self.rows:
            raise AssertionError("attempted overwrite")
        self.rows[key] = copy.deepcopy(row)


class RegistryTests(unittest.TestCase):
    def setUp(self):
        self.db = Store()
        self.first = animal()
        self.send(self.first)

    def send(self, row):
        return commit(self.db, row["author"], FAMILY, row)

    def test_lost_response_retry(self):
        self.assertEqual(self.first, self.send(animal())["accepted"])
        self.assertEqual(1, len(self.db.rows))

    def test_concurrent_transfers(self):
        winner = change(self.first, owner="b")
        self.db.racer = winner
        loser = change(self.first, owner="c", mutation="c")
        self.assertEqual(winner, self.send(loser)["conflict"])
        self.assertEqual(winner, self.send(loser)["conflict"])
        self.assertEqual(2, len(self.db.rows))
        self.assertEqual("a", self.db.get("1"*24 + "-1")["data"]["owner"])
        self.assertEqual("b", self.db.get("1"*24 + "-2")["data"]["owner"])

    def test_new_owner_only_and_no_branch_skipping(self):
        second = self.send(change(self.first, owner="b"))["accepted"]
        with self.assertRaises(Rejected):
            self.send(change(second, owner="c", mutation="c"))
        with self.assertRaises(Rejected):
            self.send(change({**second, "mutation": "f"*24}, actor="b", owner="a"))
        self.assertIn("accepted", self.send(change(second, actor="b", owner="a", mutation="d")))

    def test_transfer_guards(self):
        for row in [change(self.first, actor="c", owner="b"),
                    change(self.first, owner="outsider"),
                    change(self.first, owner="b", tag="changed"),
                    change(self.first, kind="animal", owner="b"),
                    change(self.first, kind="animal", photo="f"*24)]:
            with self.subTest(row=row), self.assertRaises(Rejected):
                self.send(row)
        with self.assertRaises(Rejected):
            commit(self.db, "b", FAMILY, self.first)
        self.assertEqual(1, len(self.db.rows))

    def test_event_author_and_completion(self):
        event = dict(id="2"*24, mutation="c"*24, base="", kind="event", rev=1,
                     author="b", time="", data=dict(animal="1"*24, type="Weight",
                     date="2026-12-19", detail="324.5", due="2027-01-01", done="no"))
        self.send(event)
        with self.assertRaises(Rejected):
            self.send(change(event, kind="event", detail="200", done="yes"))
        self.send(change(event, kind="event", done="yes"))
        self.assertEqual("b", self.db.get("2"*24 + "-1")["author"])

    @patch("src.main.Registry")
    def test_non_member_cannot_pull_or_commit(self, registry):
        registry.return_value.members.return_value = FAMILY
        context = MagicMock()
        context.req.headers = {"x-appwrite-user-id": "outsider", "x-appwrite-key": "test"}
        context.res.json.side_effect = lambda body: body
        for action in ("pull", "commit"):
            context.req.body_json = {"action": action, "row": animal()}
            self.assertIn("error", main(context))
        registry.return_value.page.assert_not_called()
        registry.return_value.append.assert_not_called()


if __name__ == "__main__":
    unittest.main()
