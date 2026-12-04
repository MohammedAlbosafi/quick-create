import Foundation

/// Builds blank Office Open XML packages (ECMA-376) in code, so no Office install
/// or bundled third-party starter file is needed.
public enum OfficeDocuments {
    static let xmlHeader = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    static let relNS = "http://schemas.openxmlformats.org/package/2006/relationships"
    static let docRelBase = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    static let nsA = "http://schemas.openxmlformats.org/drawingml/2006/main"
    static let nsR = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    static let nsP = "http://schemas.openxmlformats.org/presentationml/2006/main"
    static let nsS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    static let nsW = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

    // MARK: Shared parts

    static func contentTypes(_ overrides: [(String, String)]) -> String {
        var s = xmlHeader + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
        s += "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        s += "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        for (part, type) in overrides { s += "<Override PartName=\"\(part)\" ContentType=\"\(type)\"/>" }
        return s + "</Types>"
    }

    static func relationships(_ rels: [(id: String, type: String, target: String)]) -> String {
        var s = xmlHeader + "<Relationships xmlns=\"\(relNS)\">"
        for r in rels { s += "<Relationship Id=\"\(r.id)\" Type=\"\(docRelBase)/\(r.type)\" Target=\"\(r.target)\"/>" }
        return s + "</Relationships>"
    }

    static func coreProps(date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        let d = f.string(from: date)
        return xmlHeader + """
        <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" \
        xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" \
        xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">\
        <dcterms:created xsi:type="dcterms:W3CDTF">\(d)</dcterms:created>\
        <dcterms:modified xsi:type="dcterms:W3CDTF">\(d)</dcterms:modified>\
        </cp:coreProperties>
        """
    }

    static let appProps = xmlHeader + "<Properties xmlns=\"http://schemas.openxmlformats.org/officeDocument/2006/extended-properties\"><Application>Quick Create</Application></Properties>"

    static func packageRels(main: String) -> String {
        xmlHeader + "<Relationships xmlns=\"\(relNS)\">"
            + "<Relationship Id=\"rId1\" Type=\"\(docRelBase)/officeDocument\" Target=\"\(main)\"/>"
            + "<Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties\" Target=\"docProps/core.xml\"/>"
            + "<Relationship Id=\"rId3\" Type=\"\(docRelBase)/extended-properties\" Target=\"docProps/app.xml\"/>"
            + "</Relationships>"
    }

    static let docPropsOverrides: [(String, String)] = [
        ("/docProps/core.xml", "application/vnd.openxmlformats-package.core-properties+xml"),
        ("/docProps/app.xml", "application/vnd.openxmlformats-officedocument.extended-properties+xml"),
    ]

    // MARK: Word

    public static func docx(date: Date = Date()) -> Data {
        var z = ZipWriter(date: date)
        z.add("[Content_Types].xml", contentTypes([
            ("/word/document.xml", "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"),
            ("/word/styles.xml", "application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"),
            ("/word/settings.xml", "application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"),
        ] + docPropsOverrides))
        z.add("_rels/.rels", packageRels(main: "word/document.xml"))
        z.add("docProps/core.xml", coreProps(date: date))
        z.add("docProps/app.xml", appProps)
        z.add("word/_rels/document.xml.rels", relationships([
            ("rId1", "styles", "styles.xml"),
            ("rId2", "settings", "settings.xml"),
        ]))
        // compatibilityMode 15 = Word 2013 and later; without it Word opens the file in "Compatibility Mode".
        z.add("word/settings.xml", xmlHeader + """
        <w:settings xmlns:w="\(nsW)"><w:defaultTabStop w:val="720"/><w:characterSpacingControl w:val="doNotCompress"/>\
        <w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/>\
        </w:compat></w:settings>
        """)
        z.add("word/document.xml", xmlHeader + """
        <w:document xmlns:w="\(nsW)" xmlns:r="\(nsR)"><w:body><w:p/>\
        <w:sectPr><w:pgSz w:w="12240" w:h="15840"/>\
        <w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/>\
        </w:sectPr></w:body></w:document>
        """)
        z.add("word/styles.xml", xmlHeader + """
        <w:styles xmlns:w="\(nsW)"><w:docDefaults><w:rPrDefault><w:rPr>\
        <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/>\
        <w:sz w:val="22"/><w:szCs w:val="22"/><w:lang w:val="en-US"/></w:rPr></w:rPrDefault>\
        <w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="259" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>\
        <w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>\
        </w:styles>
        """)
        return z.finalize()
    }

    // MARK: Excel

    public static func xlsx(date: Date = Date()) -> Data {
        var z = ZipWriter(date: date)
        z.add("[Content_Types].xml", contentTypes([
            ("/xl/workbook.xml", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"),
            ("/xl/worksheets/sheet1.xml", "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"),
            ("/xl/styles.xml", "application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"),
        ] + docPropsOverrides))
        z.add("_rels/.rels", packageRels(main: "xl/workbook.xml"))
        z.add("docProps/core.xml", coreProps(date: date))
        z.add("docProps/app.xml", appProps)
        z.add("xl/_rels/workbook.xml.rels", relationships([
            ("rId1", "worksheet", "worksheets/sheet1.xml"),
            ("rId2", "styles", "styles.xml"),
        ]))
        z.add("xl/workbook.xml", xmlHeader + """
        <workbook xmlns="\(nsS)" xmlns:r="\(nsR)"><bookViews><workbookView/></bookViews>\
        <sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>
        """)
        z.add("xl/worksheets/sheet1.xml", xmlHeader + """
        <worksheet xmlns="\(nsS)" xmlns:r="\(nsR)"><dimension ref="A1"/>\
        <sheetViews><sheetView workbookViewId="0" tabSelected="1"/></sheetViews>\
        <sheetFormatPr defaultRowHeight="15"/><sheetData/>\
        <pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/></worksheet>
        """)
        z.add("xl/styles.xml", xmlHeader + """
        <styleSheet xmlns="\(nsS)">\
        <fonts count="1"><font><sz val="11"/><name val="Calibri"/><family val="2"/></font></fonts>\
        <fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>\
        <borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>\
        <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>\
        <cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs>\
        <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>\
        </styleSheet>
        """)
        return z.finalize()
    }

    // MARK: PowerPoint

    static let emptySpTree = """
    <p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>\
    <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree>
    """

    static var pmlNamespaces: String { "xmlns:a=\"\(nsA)\" xmlns:r=\"\(nsR)\" xmlns:p=\"\(nsP)\"" }

    public static func pptx(date: Date = Date()) -> Data {
        let pml = "application/vnd.openxmlformats-officedocument.presentationml"
        var z = ZipWriter(date: date)
        z.add("[Content_Types].xml", contentTypes([
            ("/ppt/presentation.xml", "\(pml).presentation.main+xml"),
            ("/ppt/slideMasters/slideMaster1.xml", "\(pml).slideMaster+xml"),
            ("/ppt/slideLayouts/slideLayout1.xml", "\(pml).slideLayout+xml"),
            ("/ppt/slides/slide1.xml", "\(pml).slide+xml"),
            ("/ppt/theme/theme1.xml", "application/vnd.openxmlformats-officedocument.theme+xml"),
            ("/ppt/presProps.xml", "\(pml).presProps+xml"),
            ("/ppt/viewProps.xml", "\(pml).viewProps+xml"),
            ("/ppt/tableStyles.xml", "\(pml).tableStyles+xml"),
        ] + docPropsOverrides))
        z.add("_rels/.rels", packageRels(main: "ppt/presentation.xml"))
        z.add("docProps/core.xml", coreProps(date: date))
        z.add("docProps/app.xml", appProps)
        z.add("ppt/_rels/presentation.xml.rels", relationships([
            ("rId1", "slideMaster", "slideMasters/slideMaster1.xml"),
            ("rId2", "slide", "slides/slide1.xml"),
            ("rId3", "theme", "theme/theme1.xml"),
            ("rId4", "presProps", "presProps.xml"),
            ("rId5", "viewProps", "viewProps.xml"),
            ("rId6", "tableStyles", "tableStyles.xml"),
        ]))
        z.add("ppt/presentation.xml", xmlHeader + """
        <p:presentation \(pmlNamespaces) saveSubsetFonts="1">\
        <p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>\
        <p:sldIdLst><p:sldId id="256" r:id="rId2"/></p:sldIdLst>\
        <p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/>\
        </p:presentation>
        """)
        z.add("ppt/presProps.xml", xmlHeader + "<p:presentationPr \(pmlNamespaces)/>")
        z.add("ppt/viewProps.xml", xmlHeader + "<p:viewPr \(pmlNamespaces)><p:gridSpacing cx=\"76200\" cy=\"76200\"/></p:viewPr>")
        z.add("ppt/tableStyles.xml", xmlHeader + "<a:tblStyleLst xmlns:a=\"\(nsA)\" def=\"{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}\"/>")
        z.add("ppt/slideMasters/_rels/slideMaster1.xml.rels", relationships([
            ("rId1", "slideLayout", "../slideLayouts/slideLayout1.xml"),
            ("rId2", "theme", "../theme/theme1.xml"),
        ]))
        z.add("ppt/slideMasters/slideMaster1.xml", xmlHeader + """
        <p:sldMaster \(pmlNamespaces)><p:cSld>\
        <p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>\(emptySpTree)</p:cSld>\
        <p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" \
        accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>\
        <p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>\
        <p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>
        """)
        z.add("ppt/slideLayouts/_rels/slideLayout1.xml.rels", relationships([
            ("rId1", "slideMaster", "../slideMasters/slideMaster1.xml"),
        ]))
        z.add("ppt/slideLayouts/slideLayout1.xml", xmlHeader + """
        <p:sldLayout \(pmlNamespaces) type="blank" preserve="1"><p:cSld name="Blank">\(emptySpTree)</p:cSld>\
        <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>
        """)
        z.add("ppt/slides/_rels/slide1.xml.rels", relationships([
            ("rId1", "slideLayout", "../slideLayouts/slideLayout1.xml"),
        ]))
        z.add("ppt/slides/slide1.xml", xmlHeader + """
        <p:sld \(pmlNamespaces)><p:cSld>\(emptySpTree)</p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>
        """)
        z.add("ppt/theme/theme1.xml", theme)
        return z.finalize()
    }

    static var theme: String {
        let solid = "<a:solidFill><a:schemeClr val=\"phClr\"/></a:solidFill>"
        func ln(_ w: Int) -> String { "<a:ln w=\"\(w)\" cap=\"flat\" cmpd=\"sng\" algn=\"ctr\">\(solid)<a:prstDash val=\"solid\"/><a:miter lim=\"800000\"/></a:ln>" }
        return xmlHeader + """
        <a:theme xmlns:a="\(nsA)" name="Office Theme"><a:themeElements>\
        <a:clrScheme name="Office">\
        <a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>\
        <a:dk2><a:srgbClr val="44546A"/></a:dk2><a:lt2><a:srgbClr val="E7E6E6"/></a:lt2>\
        <a:accent1><a:srgbClr val="4472C4"/></a:accent1><a:accent2><a:srgbClr val="ED7D31"/></a:accent2>\
        <a:accent3><a:srgbClr val="A5A5A5"/></a:accent3><a:accent4><a:srgbClr val="FFC000"/></a:accent4>\
        <a:accent5><a:srgbClr val="5B9BD5"/></a:accent5><a:accent6><a:srgbClr val="70AD47"/></a:accent6>\
        <a:hlink><a:srgbClr val="0563C1"/></a:hlink><a:folHlink><a:srgbClr val="954F72"/></a:folHlink></a:clrScheme>\
        <a:fontScheme name="Office">\
        <a:majorFont><a:latin typeface="Calibri Light"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>\
        <a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>\
        <a:fmtScheme name="Office">\
        <a:fillStyleLst>\(solid)\(solid)\(solid)</a:fillStyleLst>\
        <a:lnStyleLst>\(ln(6350))\(ln(12700))\(ln(19050))</a:lnStyleLst>\
        <a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle>\
        <a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>\
        <a:bgFillStyleLst>\(solid)\(solid)\(solid)</a:bgFillStyleLst></a:fmtScheme>\
        </a:themeElements><a:objectDefaults/><a:extraClrSchemeLst/></a:theme>
        """
    }
}
