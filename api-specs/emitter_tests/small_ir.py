"""Builds small parts of an IR, for the tests of the emitter."""

import re
from typing import Any

import emitter

Json = dict[str, Any]


def field(name: str, kind: str | Json = "string", **changes: Any) -> Json:
    """Returns a field that a caller or a reply can leave out.

    Args:
        name: the name in JSON, which is also that of the SDK.
        kind: a type, or the kind of a type without more keys.
        changes: the keys with another value.
    """
    return {
        "name": name,
        "sdk_name": name,
        "doc": "",
        "type": {"kind": kind} if isinstance(kind, str) else kind,
        "required": False,
        "nullable": False,
        "default": None,
        "clears": False,
        "secret": False,
        "redacted": False,
        "only_some_calls": False,
        "constraints": {},
        "refuses": [],
        **changes,
    }


def list_of(items: str | Json) -> Json:
    """Returns the type of a list."""
    return {"kind": "list", "items": {"kind": items} if isinstance(items, str) else items}


def map_of(values: str | Json) -> Json:
    """Returns the type of a map."""
    return {"kind": "map", "values": {"kind": values} if isinstance(values, str) else values}


def model(name: str, direction: str, *fields: Json, **changes: Any) -> Json:
    """Returns a model with these fields. The kit names the required ones that are not nullable."""
    required = [f["name"] for f in fields if f["required"] and not f["nullable"]]
    return {
        "name": name,
        "spec": "control-plane",
        "stage": "ga",
        "internal": False,
        "direction": direction,
        "kind": "object",
        "doc": "A pet.",
        "required_arguments": [] if direction == "reply" else required,
        "fields": list(fields),
        **changes,
    }


def enum(name: str, *values: str, **changes: Any) -> Json:
    """Returns an enum with these values, which have no texts."""
    return {
        "name": name,
        "spec": "control-plane",
        "stage": "ga",
        "internal": False,
        "direction": "both",
        "kind": "enum",
        "doc": "A kind of pet.",
        "values": list(values),
        "value_docs": dict.fromkeys(values, ""),
        **changes,
    }


def operation(service: str, method: str, **changes: Any) -> Json:
    """Returns an operation that has nothing special."""
    return {
        "name": "list_pets",
        "service": service,
        "method": method,
        "http_method": "GET",
        "path": "/v2/pets",
        "server": "api",
        "container_path": None,
        "container_only": None,
        "query": [],
        "paging": None,
        "resend": {"rule": "if_failed", "exceptions": []},
        "waits_for_sync": False,
        **changes,
    }


def query(name: str, kind: str = "string", **changes: Any) -> Json:
    """Returns a filter of a list."""
    return {
        "name": name,
        "type": {"kind": kind},
        "source": "filter",
        "repeated": False,
        "send": "if_set",
        "refuses": [],
        **changes,
    }


def emit(*models: Json, operations: tuple[Json, ...] = ()) -> dict[str, str]:
    """Returns the text of each file for an IR with these models and operations."""
    return emitter.emit({"format": 1, "models": list(models), "operations": list(operations)})


def ruby(changed: Json, *others: Json) -> str:
    """Returns the file of the first model. The others are those that it names."""
    start = re.compile(rf"^    (class|module) {changed['name']}\b", re.MULTILINE)
    files = emit(changed, *others)
    return next(files[name] for name in files if name.endswith(".rb") and start.search(files[name]))


def rules(direction: str, *fields: Json, **changes: Any) -> str:
    """Returns the class of a model with these fields, on one line and without its texts."""
    lines = ruby(model("Pet", direction, *fields, **changes)).split("\n")
    return " ".join(line.strip() for line in lines if not line.strip().startswith("#"))
