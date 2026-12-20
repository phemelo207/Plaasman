"""Appwrite Python Function. Execute permission: family team only."""
import json
import os
import re
from datetime import date, datetime, timezone
from urllib.error import HTTPError
from urllib.parse import urlencode, quote
from urllib.request import Request, urlopen


class Rejected(Exception):
    pass


def require(condition, message="Invalid record"):
    if not condition:
        raise Rejected(message)


def valid_day(value):
    try:
        return date.fromisoformat(value).isoformat() == value
    except (ValueError, TypeError):
        return False


def query(method, attribute, *values):
    result = {"method": method}
    if attribute:
        result["attribute"] = attribute
    if values:
        result["values"] = values
    return json.dumps(result)


class Registry:
    def __init__(self, key):
        self.key = key
        self.team = os.environ["TEAM_ID"]
        self.rows = f"/tablesdb/{os.environ['DATABASE_ID']}/tables/changes/rows"

    def api(self, path, body=None, queries=()):
        if queries:
            path += "?" + urlencode([("queries[]", q) for q in queries])
        req = Request(os.environ["APPWRITE_FUNCTION_API_ENDPOINT"] + path,
                      data=json.dumps(body).encode() if body is not None else None,
                      headers={"Content-Type": "application/json",
                               "X-Appwrite-Project": os.environ["APPWRITE_FUNCTION_PROJECT_ID"],
                               "X-Appwrite-Key": self.key})
        with urlopen(req, timeout=8) as response:
            return json.load(response)

    def members(self):
        result = self.api(f"/teams/{self.team}/memberships")
        return {m["userId"]: m["userName"] or m["userId"]
                for m in result["memberships"] if m["confirm"]}

    def page(self, cursor):
        queries = [query("orderAsc", "$sequence"), query("limit", "", 50)]
        if cursor:
            queries.append(query("cursorAfter", "", cursor))
        return [json.loads(r["payload"]) for r in self.api(self.rows, queries=queries)["rows"]]

    def get(self, key):
        try:
            return json.loads(self.api(self.rows + "/" + quote(key, safe=""))["payload"])
        except HTTPError as exc:
            if exc.code != 404:
                raise
            return None

    def append(self, row):
        self.api(self.rows, {"rowId": row["id"] + "-" + str(row["rev"]),
                             "data": {"payload": json.dumps(row, ensure_ascii=False)},
                             "permissions": [f'read("team:{self.team}")']})

    def photo_exists(self, file_id):
        item = self.api(f"/storage/buckets/{os.environ['BUCKET_ID']}/files/{file_id}")
        return item["mimeType"] == "image/jpeg" and item["chunksUploaded"] == item["chunksTotal"]


def check_id(value):
    require(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{24}", value), "Invalid ID")


def commit(db, actor, members, row):
    require(isinstance(row, dict))
    require(set(row) == {"id", "rev", "mutation", "base", "kind", "author", "time", "data"})
    check_id(row["id"])
    check_id(row["mutation"])
    rev = row["rev"]
    require(type(rev) is int and 1 <= rev <= 999999)
    require(actor == row["author"], "Wrong account")
    key = row["id"] + "-"
    existing = db.get(key + str(rev))
    if existing:
        if existing["mutation"] == row["mutation"] and existing["author"] == actor:
            return {"accepted": existing}
        return {"conflict": existing}
    previous = db.get(key + str(rev - 1)) if rev > 1 else None
    require(rev == 1 or previous, "Missing prior revision")
    require(row["base"] == (previous["mutation"] if previous else ""), "Stale branch")
    d = row["data"]
    require(isinstance(d, dict) and len(json.dumps(d)) < 14000)
    require(all(isinstance(v, str) and len(v) <= 2000 for v in d.values()))
    kind = row["kind"]
    old = previous["data"] if previous else {}
    if kind in ("animal", "transfer"):
        require(not previous or previous["kind"] in ("animal", "transfer"))
        require(set(d) == {"tag", "breed", "sex", "colour", "birth", "estimated", "status",
                           "dam", "sire", "notes", "owner", "photo"})
        require(d["tag"].strip() and d["sex"] in ("Male", "Female", "Unknown"))
        require(d["status"] in ("Active", "Sold", "Missing", "Deceased"))
        require(not d["birth"] or valid_day(d["birth"]))
        for parent in ("dam", "sire"):
            if d[parent]:
                check_id(d[parent])
                require(d[parent] != row["id"] and d["dam"] != d["sire"])
                require((db.get(d[parent] + "-1") or {}).get("kind") == "animal", "Unknown parent")
        if kind == "transfer":
            require(old and old["owner"] == actor, "Only the current owner may transfer")
            require(d["owner"] in members and d["owner"] != actor, "Invalid new owner")
            require(d == {**old, "owner": d["owner"]}, "Transfer cannot edit other fields")
        else:
            require(d["owner"] == old["owner"] if old else d["owner"] in members,
                    "Use an ownership transfer")
        if d["photo"] and d["photo"] != old.get("photo"):
            check_id(d["photo"])
            require(db.photo_exists(d["photo"]), "Photo not uploaded")
    else:
        require(kind == "event" and (not previous or previous["kind"] == "event"))
        require(set(d) == {"animal", "type", "date", "detail", "due", "done"})
        check_id(d["animal"])
        require((db.get(d["animal"] + "-1") or {}).get("kind") == "animal", "Unknown animal")
        require(d["type"] in ("Health", "Vaccination", "Breeding", "Birth", "Weight", "Note", "Reminder"))
        require(valid_day(d["date"]) and (not d["due"] or valid_day(d["due"])))
        require(d["detail"].strip() and (d["type"] != "Reminder" or d["due"]))
        if d["type"] == "Weight":
            require(re.fullmatch(r"\d{1,5}(\.\d{1,3})?", d["detail"]) and float(d["detail"]) > 0)
        require(d["done"] in ("yes", "no"))
        require(not old or (d == {**old, "done": "yes"} and old["due"]), "Events are immutable")
    # One row is both the full snapshot and the history entry. A unique
    # (record, revision) row ID makes a racing writer fail atomically.
    row["time"] = datetime.now(timezone.utc).isoformat()
    try:
        db.append(row)
    except HTTPError as exc:
        if exc.code != 409:
            raise
        exc.close()
        winner = db.get(key + str(rev))
        if winner and winner["mutation"] == row["mutation"] and winner["author"] == actor:
            return {"accepted": winner}
        return {"conflict": winner}
    return {"accepted": row}


def main(context):
    try:
        actor = context.req.headers.get("x-appwrite-user-id")
        db = Registry(context.req.headers["x-appwrite-key"])
        members = db.members()
        require(actor in members, "Not a family member")
        body = context.req.body_json
        if body["action"] == "pull":
            return context.res.json({"members": members, "rows": db.page(body.get("cursor"))})
        require(body["action"] == "commit")
        return context.res.json(commit(db, actor, members, body["row"]))
    except Rejected as exc:
        return context.res.json({"error": str(exc)})
    except (KeyError, ValueError, TypeError):
        return context.res.json({"error": "Check function configuration and data"})
    except Exception as exc:
        context.error(type(exc).__name__)
        return context.res.json({"error": "Registry unavailable; try again later"})
