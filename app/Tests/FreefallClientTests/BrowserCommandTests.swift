import FreefallCore
import Testing

@Suite struct BrowserCommandTests {
    static let cases: [(String, BrowserAction)] = [
        ("close the Walmart tab", .closeNamed("walmart")), ("Can you close the walmart.com tab please", .closeNamed("walmart")),
        ("Close Walmart tab", .closeNamed("walmart")), ("close Walmart", .closeNamed("walmart")),
        ("cierra la pestaña de Walmart", .closeNamed("walmart")), ("close the tab", .closeTab), ("close this tab", .closeTab),
        ("close tab", .closeTab), ("cierra la pestaña", .closeTab), ("close the tab in Firefox", .closeTab),
        ("reopen the last closed tab", .reopenTab), ("bring back that tab", .reopenTab),
        ("next tab", .nextTab), ("go to the previous tab", .previousTab), ("go to tab 2", .tab(2)), ("go to the first tab", .tab(1)),
        ("switch to the Reddit tab", .switchTo("reddit")), ("go back to the Walmart tab", .switchTo("walmart")),
        ("go back", .back), ("back", .back), ("go back to the previous page", .back), ("go forward", .forward),
        ("refresh the page", .reload), ("reload", .reload), ("open a new window", .newWindow),
        ("scroll down", .scrollDown(pages: 1)), ("scroll down a little bit more", .scrollDown(pages: 1)),
        ("scroll down a lot", .scrollDown(pages: 3)), ("scroll back up", .scrollUp(pages: 1)),
        ("scroll to the bottom", .bottom), ("scroll all the way down", .bottom), ("go back to the top of the page", .top),
        ("scroll all the way back up", .top), ("zoom in", .zoomIn), ("make the text bigger", .zoomIn), ("zoom out", .zoomOut),
        ("baja", .scrollDown(pages: 1)), ("regresa", .back),
    ]

    @Test(arguments: cases) func reads(_ c: (String, BrowserAction)) { #expect(BrowserCommand.parse(c.0) == c.1) }

    @Test(arguments: ["close all tabs", "close the other tabs", "close the other tab", "close the door", "close Calculator", "close the window",
                      "close the Walmart tab and open Reddit", "go back home and rest", "scroll down and click the second one",
                      "open the Walmart tab", "go to walmart.com", "back up my files", "what's on my screen"])
    func leavesTheRest(_ said: String) { #expect(BrowserCommand.parse(said) == nil) }

    @Test func theRightTabOnly() {
        #expect(BrowserCommand.matches("walmart", title: "Walmart.com | Save Money. Live Better", url: nil))
        #expect(BrowserCommand.matches("walmart", title: "Robot or human?", url: "https://www.walmart.com/blocked"))
        #expect(BrowserCommand.matches("google", title: "Google", url: nil))
        #expect(!BrowserCommand.matches("google", title: "Reddit - Google Chrome", url: nil))
        #expect(!BrowserCommand.matches("google", title: "Mail - Google Chrome - Chris", url: "https://mail.example.com"))
        #expect(!BrowserCommand.matches("walmart", title: "Target : Expect More", url: "https://www.target.com/?from=walmart.com"))
        #expect(!BrowserCommand.matches("x", title: "", url: nil))
    }
}
