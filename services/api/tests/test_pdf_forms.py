"""Book PDFs with interactive form fields: inert fields are accepted (two official NCTB books
carry them), anything that can act is still refused. Synthetic PDFs only; no textbook file."""

import io

import pytest
from pypdf import PdfReader, PdfWriter
from pypdf.generic import ArrayObject, DictionaryObject, NameObject, NumberObject, TextStringObject

from services.api.sources import check_book_pdf

from test_real_books import scanned_pdf


def with_form(field_extra=None, form_extra=None, kids=0) -> bytes:
    writer = PdfWriter(clone_from=PdfReader(io.BytesIO(scanned_pdf(2))))
    page = writer.pages[0]

    def widget(name):
        d = DictionaryObject(
            {
                NameObject("/Type"): NameObject("/Annot"),
                NameObject("/Subtype"): NameObject("/Widget"),
                NameObject("/FT"): NameObject("/Tx"),
                NameObject("/T"): TextStringObject(name),
                NameObject("/Rect"): ArrayObject([NumberObject(n) for n in (10, 10, 60, 30)]),
            }
        )
        return d

    field = widget("name")
    for k, v in (field_extra or {}).items():
        field[NameObject(k)] = v
    ref = writer._add_object(field)
    children = []
    for i in range(kids):
        child = widget(f"kid{i}")
        child[NameObject("/Parent")] = ref
        children.append(writer._add_object(child))
    if children:
        field[NameObject("/Kids")] = ArrayObject(children)
    page[NameObject("/Annots")] = ArrayObject([ref, *children])
    form = DictionaryObject({NameObject("/Fields"): ArrayObject([ref])})
    for k, v in (form_extra or {}).items():
        form[NameObject(k)] = v
    writer._root_object[NameObject("/AcroForm")] = writer._add_object(form)
    out = io.BytesIO()
    writer.write(out)
    return out.getvalue()


def js(code="app.alert(1)"):
    return DictionaryObject(
        {NameObject("/S"): NameObject("/JavaScript"), NameObject("/JS"): TextStringObject(code)}
    )


def test_inert_form_fields_are_accepted():
    assert check_book_pdf(with_form()) == 2
    assert check_book_pdf(with_form(kids=3)) == 2
    link = DictionaryObject(
        {NameObject("/S"): NameObject("/URI"), NameObject("/URI"): TextStringObject("https://x")}
    )
    assert check_book_pdf(with_form({"/A": link})) == 2


@pytest.mark.parametrize(
    "field_extra,form_extra",
    [
        ({"/AA": DictionaryObject({NameObject("/K"): js()})}, None),  # keystroke script
        ({"/A": js()}, None),
        (
            {
                "/A": DictionaryObject(
                    {
                        NameObject("/S"): NameObject("/SubmitForm"),
                        NameObject("/F"): TextStringObject("https://x"),
                    }
                )
            },
            None,
        ),
        (None, {"/XFA": TextStringObject("<xdp/>")}),
        (None, {"/CO": ArrayObject([])}),
    ],
)
def test_forms_that_can_act_are_refused(field_extra, form_extra):
    with pytest.raises(ValueError, match="active"):
        check_book_pdf(with_form(field_extra, form_extra))


def test_a_script_on_a_child_field_is_refused():
    pdf = with_form(kids=2)
    reader = PdfReader(io.BytesIO(pdf))
    writer = PdfWriter(clone_from=reader)
    form = writer._root_object["/AcroForm"].get_object()
    kid = form["/Fields"][0].get_object()["/Kids"][1].get_object()
    kid[NameObject("/AA")] = DictionaryObject({NameObject("/C"): js()})
    out = io.BytesIO()
    writer.write(out)
    with pytest.raises(ValueError, match="active"):
        check_book_pdf(out.getvalue())
