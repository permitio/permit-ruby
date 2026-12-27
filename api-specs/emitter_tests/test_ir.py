"""Tests of the decisions of the emitter against the IR of the kit."""

import json
import unittest
from pathlib import Path

import emitter

IR = json.loads(Path(__file__).parents[1].joinpath("ir.json").read_text(encoding="utf-8"))
OF_A_PERSON = {"email", "first_name", "last_name"}
REFUSED = {"RoleCreateBulk.description"}
"""A nil raises here, because a role that is replaced can have a description."""


def _null_has_no_use() -> set[str]:
    """Returns the fields of requests where the API reads null like a field that is left out."""
    return {
        f"{model['name']}.{field['name']}"
        for model in IR["models"]
        if model["direction"] != "reply"
        for field in model.get("fields", [])
        if field["nullable"] and not field["clears"] and not field["required"]
    }


class DecisionTest(unittest.TestCase):
    def test_a_person_has_decided_about_nil_as_a_description(self) -> None:
        found = {name for name in _null_has_no_use() if name.endswith(".description")}
        decided = {name for name in emitter.LEFT_OUT if name.endswith(".description")}
        self.assertEqual(found, decided | REFUSED)

    def test_each_field_whose_nil_is_left_out_exists(self) -> None:
        self.assertLessEqual(emitter.LEFT_OUT, _null_has_no_use())
        self.assertEqual(len(emitter.LEFT_OUT), 14)

    def test_each_field_that_is_always_sent_exists(self) -> None:
        fields = {
            f"{model['name']}.{field['name']}"
            for model in IR["models"]
            if model["direction"] != "reply"
            for field in model.get("fields", [])
        }
        self.assertLessEqual(emitter.ALWAYS_SENT, fields)

    def test_each_field_that_refuses_nil_is_sent_as_null_if_it_is_left_out(self) -> None:
        sent_as_null = {
            f"{model['name']}.{field['name']}"
            for model in IR["models"]
            if model["direction"] == "request"
            for field in model.get("fields", [])
            if field["required"] and field["nullable"] and not field["clears"]
        }
        self.assertLessEqual(emitter.NIL_REFUSED, sent_as_null)

    def test_the_models_that_are_written_by_hand_exist(self) -> None:
        names = {model["name"] for model in IR["models"] if not model["internal"]}
        self.assertLessEqual(emitter.BY_HAND, names)

    def test_writes_each_model_and_each_route_once(self) -> None:
        files = emitter.emit(IR)
        self.assertEqual(sum("/models/" in name for name in files), 181)
        self.assertEqual(files["lib/permit/generated/routes.rb"].count(" = Route.of("), 204)
        self.assertEqual(files["sig/permit/generated/routes.rbs"].count(": Route\n"), 204)

    def test_the_same_ir_gives_the_same_files(self) -> None:
        self.assertEqual(emitter.emit(IR), emitter.emit(IR))


if __name__ == "__main__":
    unittest.main()
