import pytest

from freefall import everyday, instant


@pytest.mark.parametrize(
    "text, want",
    [
        ("can you go to walmart.com", "https://walmart.com"),
        ("Go to Walmart.com.", "https://Walmart.com"),
        ("go to walmart dot com", "https://walmart.com"),
        ("Open the Walmart tab", "https://www.walmart.com"),
        ("Open Reddit", "https://www.reddit.com"),
        ("open a new tab", "https://www.google.com"),
        ("open a new tab and go to walmart.com", "https://walmart.com"),
        ("can you check the weather", "Weather"),
        ("check the weather in Phoenix", "https://www.google.com/search?q=weather+Phoenix"),
        ("abre la calculadora", "Calculator"),
        ("open calculator", "calculator"),
        ("can you open the calculator app please", "calculator"),
        ("could you launch Calculator for me", "Calculator"),
        ("open Safari", "Safari"),
    ],
)
def test_everyday_requests_open_something_with_no_model(text, want):
    got = instant.match(text, app="Finder", platform="macos")
    assert got == instant.Intent("open", text=want)


@pytest.mark.parametrize(
    "text",
    [
        "go to walmart.com and find a TV",
        "open Reddit and read the first post",
        "what's the weather",
        "go to the store",
        "go to sleep",
        "start the dishwasher and open the door",
        "how do I open a new tab",
    ],
)
def test_other_requests_still_go_to_the_model(text):
    assert instant.match(text, app="Finder", platform="macos") is None


def test_a_new_tab_in_a_browser_is_still_the_shortcut():
    assert instant.match("open a new tab", app="Safari", platform="macos").keys == ("cmd", "t")


def test_links_are_only_https():
    assert everyday.match("go to file:///etc/passwd") is None
    assert everyday.match("go to javascript:alert(1)") is None


def test_no_credits_is_said_in_plain_words():
    from types import SimpleNamespace

    from freefall.server.session import failure_message

    r = SimpleNamespace(
        status="error",
        failed_model="openai:gpt-6-luna",
        error="OpenAI Responses: error: You have no credits remaining. (credit_balance_exhausted)",
    )
    assert failure_message(r).startswith("Your OpenAI account is out of credits")
    r.error = "timed out"
    assert failure_message(r).startswith("Model call failed (openai:gpt-6-luna)")
