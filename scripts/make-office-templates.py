#!/usr/bin/env python3
"""从 Office Open XML 结构生成 Newlet 的空白模板，只使用 Python 标准库。"""

from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

OUTPUT = Path(__file__).resolve().parents[1] / "Resources" / "Templates"
SCHEMA = "http://schemas.openxmlformats.org"
REL = f"{SCHEMA}/officeDocument/2006/relationships"
PKG = f"{SCHEMA}/package/2006"
MIME = "application/vnd.openxmlformats-officedocument."


def relationships(*targets):
    items = "".join(
        f'<Relationship Id="rId{i}" Type="{REL}/{kind}" Target="{path}"/>'
        for i, (kind, path) in enumerate(targets, 1)
    )
    return f'<Relationships xmlns="{PKG}/relationships">{items}</Relationships>'


def write_package(filename, main_part, xml, types):
    outputs = {
        "[Content_Types].xml": (
            f'<Types xmlns="{PKG}/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            + "".join(f'<Override PartName="/{part}" ContentType="{MIME}{kind}+xml"/>' for part, kind in types.items())
            + "</Types>"
        ),
        "_rels/.rels": relationships(("officeDocument", main_part)),
        **xml,
    }
    with ZipFile(OUTPUT / filename, "w") as archive:
        for name, content in outputs.items():
            entry = ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            entry.compress_type = ZIP_DEFLATED
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, '<?xml version="1.0" encoding="UTF-8"?>\n' + content)


def make_word():
    path = "word/document.xml"
    write_package(
        "word.docx",
        path,
        {path: f'<w:document xmlns:w="{SCHEMA}/wordprocessingml/2006/main"><w:body><w:p/></w:body></w:document>'},
        {path: "wordprocessingml.document.main"},
    )


def make_excel():
    main = "xl/workbook.xml"
    sheet = "xl/worksheets/sheet1.xml"
    namespace = f'{SCHEMA}/spreadsheetml/2006/main'
    write_package(
        "excel.xlsx",
        main,
        {
            main: f'<workbook xmlns="{namespace}" xmlns:r="{REL}"><sheets>'
                  '<sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>',
            sheet: f'<worksheet xmlns="{namespace}"><sheetData/></worksheet>',
            "xl/_rels/workbook.xml.rels": relationships(("worksheet", "worksheets/sheet1.xml")),
        },
        {main: "spreadsheetml.sheet.main", sheet: "spreadsheetml.worksheet"},
    )


def theme_xml():
    drawing = "http://schemas.openxmlformats.org/drawingml/2006/main"
    colors = {
        "dk1": "171727", "lt1": "FFFFFF", "dk2": "343447", "lt2": "F5F5FA",
        "accent1": "303399", "accent2": "007D71", "accent3": "955119",
        "accent4": "7A378D", "accent5": "176095", "accent6": "53741B",
        "hlink": "1654B2", "folHlink": "743A86",
    }
    color_scheme = "".join(f'<a:{name}><a:srgbClr val="{value}"/></a:{name}>' for name, value in colors.items())
    font_scheme = "".join(
        f'<a:{kind}Font><a:latin typeface="Arial"/><a:ea typeface=""/><a:cs typeface=""/></a:{kind}Font>'
        for kind in ("major", "minor")
    )
    fill = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
    lines = "".join(f'<a:ln w="{width}">{fill}<a:prstDash val="solid"/></a:ln>' for width in (9525, 25400, 38100))
    effects = "<a:effectStyle><a:effectLst/></a:effectStyle>" * 3
    return (
        f'<a:theme xmlns:a="{drawing}" name="Newlet">'
        f'<a:themeElements><a:clrScheme name="Newlet">{color_scheme}</a:clrScheme>'
        f'<a:fontScheme name="Newlet">{font_scheme}</a:fontScheme>'
        f'<a:fmtScheme name="Newlet"><a:fillStyleLst>{fill * 3}</a:fillStyleLst>'
        f'<a:lnStyleLst>{lines}</a:lnStyleLst><a:effectStyleLst>{effects}</a:effectStyleLst>'
        f'<a:bgFillStyleLst>{fill * 3}</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>'
    )


def make_powerpoint():
    main = "ppt/presentation.xml"
    slide = "ppt/slides/slide1.xml"
    master = "ppt/slideMasters/slideMaster1.xml"
    layout = "ppt/slideLayouts/slideLayout1.xml"
    theme = "ppt/theme/theme1.xml"
    ns = (
        f'xmlns:p="{SCHEMA}/presentationml/2006/main" xmlns:r="{REL}" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"'
    )
    empty_slide = (
        '<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/>'
        '<p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>'
    )
    color_inheritance = '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
    write_package(
        "powerPoint.pptx",
        main,
        {
            main: f'<p:presentation {ns}><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/>'
                  '</p:sldMasterIdLst><p:sldIdLst><p:sldId id="256" r:id="rId2"/></p:sldIdLst>'
                  '<p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>',
            slide: f'<p:sld {ns}>{empty_slide}{color_inheritance}</p:sld>',
            master: (
                f'<p:sldMaster {ns}>{empty_slide}<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" '
                'accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" '
                'accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
                '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>'
            ),
            layout: f'<p:sldLayout {ns} type="blank" preserve="1">{empty_slide}{color_inheritance}</p:sldLayout>',
            theme: theme_xml(),
            "ppt/_rels/presentation.xml.rels": relationships(("slideMaster", "slideMasters/slideMaster1.xml"), ("slide", "slides/slide1.xml")),
            "ppt/slides/_rels/slide1.xml.rels": relationships(("slideLayout", "../slideLayouts/slideLayout1.xml")),
            "ppt/slideMasters/_rels/slideMaster1.xml.rels": relationships(("slideLayout", "../slideLayouts/slideLayout1.xml"), ("theme", "../theme/theme1.xml")),
            "ppt/slideLayouts/_rels/slideLayout1.xml.rels": relationships(("slideMaster", "../slideMasters/slideMaster1.xml")),
        },
        {
            main: "presentationml.presentation.main",
            slide: "presentationml.slide",
            master: "presentationml.slideMaster",
            layout: "presentationml.slideLayout",
            theme: "theme",
        },
    )


if __name__ == "__main__":
    make_word()
    make_excel()
    make_powerpoint()
