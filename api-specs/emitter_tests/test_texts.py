"""Tests of the comments."""

import unittest

from emitter_tests.small_ir import field, model, ruby


def _written(doc: str, **changes: str) -> str:
    return ruby(model("Pet", "reply", field("a", doc=doc), **changes))


class TextTest(unittest.TestCase):
    def test_links_lead_to_methods_models_and_fields(self) -> None:
        for link, target in {
            "[[petOwners.listAll]]": "{Permit::Services::PetOwners#list_all}",
            "[[permit.filterObjects]]": "{Permit::Checks#filter_objects}",
            "[[Pet]]": "{Permit::Models::Pet}",
            "[[Pet.a]]": "{Permit::Models::Pet#a}",
            "[[User]]": "{Permit::User}",
        }.items():
            with self.subTest(link):
                self.assertIn(f"      # See {target}.\n", _written(f"See {link}."))

    def test_a_link_to_a_field_has_its_name_in_ruby(self) -> None:
        pet = model(
            "Pet",
            "reply",
            field("when", sdk_name="settings", doc="See [[Pet.when]] and [[Pet.object_id]]."),
            field("object_id"),
        )
        self.assertIn(
            "# See {Permit::Models::Pet#settings} and {Permit::Models::Pet#object_uuid}.\n",
            ruby(pet),
        )

    def test_a_text_is_no_markup(self) -> None:
        text = _written(r"A {b} of <c:d>, *e* or \f by @g, but `{h} <i> *j* \ @k` as it is.")
        self.assertIn(
            r"# A \{b} of \<c:d>, \*e\* or \\f by \@g, but `{h} <i> *j* \ @k` as it is.", text
        )

    def test_paragraphs_are_sentences(self) -> None:
        text = _written("the first\npart\n\n`x` is next.\n\nid_of a pet (or two)\n\nlast one?")
        self.assertIn(
            "      # The first part.\n      #\n      # `x` is next.\n      #\n"
            "      # id_of a pet (or two).\n      #\n      # Last one?\n",
            text,
        )

    def test_a_text_without_words_says_nothing(self) -> None:
        self.assertIn("}.freeze\n\n      # @return [String, nil]\n", _written("..."))

    def test_no_line_is_longer_than_a_hundred_characters(self) -> None:
        for words in range(12, 30):
            text = _written("word " * words + "[[petOwners.listAll]] and more.")
            self.assertLessEqual(max(map(len, text.split("\n"))), 100)

    def test_code_and_links_stay_on_one_line(self) -> None:
        for words in range(10, 30):
            text = _written("word " * words + "`{ a: 1, b: 2 }` and [[petOwners.listAll]].")
            self.assertIn("`{ a: 1, b: 2 }`", text)
            self.assertIn("{Permit::Services::PetOwners#list_all}", text)

    def test_early_access(self) -> None:
        self.assertIn(
            "    # A pet.\n    #\n    # Early access: the API can change, and this class with it,"
            " also in a minor release.\n    class Pet < Model\n",
            _written("", stage="early-access"),
        )

    def test_stops_at_a_stage_that_it_does_not_know(self) -> None:
        with self.assertRaisesRegex(ValueError, "stage of Pet 'gone'"):
            _written("", stage="gone")

    def test_stops_at_a_class_without_a_text(self) -> None:
        with self.assertRaisesRegex(ValueError, "Pet has no text"):
            ruby(model("Pet", "reply", doc=""))


if __name__ == "__main__":
    unittest.main()
