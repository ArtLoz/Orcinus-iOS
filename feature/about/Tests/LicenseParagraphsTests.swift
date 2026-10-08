// Port of :feature:about LicenseParagraphsTest.kt of the Android version.

@testable import FeatureAbout
import Testing

@Suite struct LicenseParagraphsTests {
    @Test func joinsHardWrappedLines() {
        let text = """
            Permission is hereby granted, free of charge, to any person obtaining a copy
            of this software and associated documentation files.

            THE SOFTWARE IS PROVIDED "AS IS".
            """

        #expect(
            licenseParagraphs(text) == [
                "Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files.",
                "THE SOFTWARE IS PROVIDED \"AS IS\".",
            ]
        )
    }

    @Test func keepsListItemsOnTheirOwnLines() {
        let text = "  a) The work must carry prominent notices stating that you modified\n  it, and giving a relevant date.\n  b) The work must carry prominent notices."

        #expect(
            licenseParagraphs(text) ==
                ["a) The work must carry prominent notices stating that you modified it, and giving a relevant date.\nb) The work must carry prominent notices."]
        )
    }

    @Test func keepsCentredTitleLines() {
        let text = "                    GNU GENERAL PUBLIC LICENSE\n                       Version 2, June 1991"

        #expect(licenseParagraphs(text) == ["GNU GENERAL PUBLIC LICENSE\nVersion 2, June 1991"])
    }

    @Test func keepsColumnLayout() {
        let text = "Qhull, Copyright (c) 1993-2020\nC.B. Barber          Arlington, MA"

        #expect(licenseParagraphs("\r\n\r\n\(text)\r\n") == [text])
    }
}
