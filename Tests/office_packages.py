"""核验 v0.2.0 内置空白 Office 文件的 ZIP、XML、内容类型和内部关系。"""

from pathlib import Path, PurePosixPath
from posixpath import normpath
from xml.etree import ElementTree
from zipfile import ZipFile

TEMPLATES = Path(__file__).resolve().parents[1] / "Resources" / "Templates"
SCHEMA = "http://schemas.openxmlformats.org"
PARTS = {
    "word.docx": ("word/document.xml", "wordprocessingml", "document", 3),
    "excel.xlsx": ("xl/workbook.xml", "spreadsheetml", "workbook", 5),
    "powerPoint.pptx": ("ppt/presentation.xml", "presentationml", "presentation", 11),
}

for filename, (main, schema, root, entries) in PARTS.items():
    with ZipFile(TEMPLATES / filename) as archive:
        assert archive.testzip() is None, filename
        names = archive.namelist()
        assert len(names) == entries == len(set(names)), (filename, names)
        assert not any(part.startswith("docProps/") or "vba" in part.lower() for part in names), filename
        parts = {}
        for name in names:
            content = archive.read(name)
            assert b"<!DOCTYPE" not in content, filename
            parts[name] = ElementTree.fromstring(content)

        assert parts[main].tag == f"{{{SCHEMA}/{schema}/2006/main}}{root}", filename
        content_parts = {item.attrib["PartName"].lstrip("/") for item in parts["[Content_Types].xml"] if "PartName" in item.attrib}
        assert content_parts == {name for name in names if name.endswith(".xml") and name != "[Content_Types].xml"}, filename
        assert parts["_rels/.rels"][0].attrib["Target"] == main, filename
        for name in (item for item in names if item.endswith(".rels")):
            parent = PurePosixPath(name).parent.parent
            identifiers = set()
            for rel in parts[name]:
                target = rel.attrib["Target"]
                assert rel.attrib.get("TargetMode", "Internal") == "Internal", filename
                assert rel.attrib["Id"] not in identifiers and not target.startswith("/") and "://" not in target, filename
                identifiers.add(rel.attrib["Id"])
                assert normpath(str(parent / target)) in parts, (name, target)

        if filename == "word.docx":
            body = parts[main][0]
            assert len(body) == 1 and len(body[0]) == 0
        if filename == "excel.xlsx":
            assert len(parts["xl/worksheets/sheet1.xml"][0]) == 0
        if filename == "powerPoint.pptx":
            slide_tree = parts["ppt/slides/slide1.xml"][0][0]
            assert len(slide_tree) == 2

    print(f"通过  {filename}，{entries} 个有效 XML 或关系部件")
