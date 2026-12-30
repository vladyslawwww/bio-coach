#!/usr/bin/env bash
# Custom deterministic monorepo architecture, cycle-detection, and anti-shortcut linter.
# Enforces monorepo.json boundaries, DFS acyclic dependency graph, purity, test presence,
# and ADR-0012 / ADR-0013 boundaries via a Swift lexical scanner.
# Usage:
#   ./scripts/arch-check.sh            (verify repository architecture)
#   ./scripts/arch-check.sh --verify   (run deterministic self-tests)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

python3 - "$REPO_ROOT" "$@" <<'PY'
from __future__ import annotations
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

repo_root = sys.argv[1]
cli_args = sys.argv[2:]

RETIRED_IOS_VIEW_NAMES = {
    "TrainingView",
    "DailyCoachView",
    "CalendarPlanView",
    "BYOKView",
}
RETIRED_IOS_VIEW_FILES = {f"{name}.swift" for name in RETIRED_IOS_VIEW_NAMES}
TYPE_DECL_KEYWORDS = {"struct", "class", "actor", "enum", "typealias"}
IMPORT_SUBKIND_KEYWORDS = {
    "typealias",
    "struct",
    "class",
    "enum",
    "protocol",
    "let",
    "var",
    "func",
}
NON_IMPORT_PREV_KEYWORDS = {
    "case",
}


SWIFT_WHITESPACE = " \t\r\n\x0b\x0c\x00\xa0"
SWIFT_HORIZ_WHITESPACE = " \t\x0b\x0c\x00\xa0"


def is_swift_identifier_head(c: str) -> bool:
    """Match Swift Lexical Structure `identifier-head`."""
    cp = ord(c)
    if (0x41 <= cp <= 0x5A) or (0x61 <= cp <= 0x7A) or cp == 0x5F:
        return True
    if cp < 0x80:
        return False
    return (
        cp in {0x00A8, 0x00AA, 0x00AD, 0x00AF, 0x2054}
        or (0x00B2 <= cp <= 0x00B5)
        or (0x00B7 <= cp <= 0x00BA)
        or (0x00BC <= cp <= 0x00BE)
        or (0x00C0 <= cp <= 0x00D6)
        or (0x00D8 <= cp <= 0x00F6)
        or (0x00F8 <= cp <= 0x02FF)
        or (0x0370 <= cp <= 0x167F)
        or (0x1681 <= cp <= 0x180D)
        or (0x180F <= cp <= 0x1DBF)
        or (0x1E00 <= cp <= 0x1FFF)
        or (0x200B <= cp <= 0x200D)
        or (0x202A <= cp <= 0x202E)
        or (0x203F <= cp <= 0x2040)
        or (0x2060 <= cp <= 0x20CF)
        or (0x2100 <= cp <= 0x218F)
        or (0x2460 <= cp <= 0x24FF)
        or (0x2776 <= cp <= 0x2793)
        or (0x2C00 <= cp <= 0x2DFF)
        or (0x2E80 <= cp <= 0x2FFF)
        or (0x3004 <= cp <= 0x3007)
        or (0x3021 <= cp <= 0x302F)
        or (0x3031 <= cp <= 0xD7FF)
        or (0xF900 <= cp <= 0xFD3D)
        or (0xFD40 <= cp <= 0xFDCF)
        or (0xFDF0 <= cp <= 0xFE1F)
        or (0xFE30 <= cp <= 0xFE44)
        or (0xFE47 <= cp <= 0xFFFD)
        or (0x10000 <= cp <= 0xEFFFD and (cp & 0xFFFF) <= 0xFFFD)
    )


def is_swift_identifier_char(c: str) -> bool:
    """Match Swift Lexical Structure `identifier-character`."""
    cp = ord(c)
    if 0x30 <= cp <= 0x39:
        return True
    if (
        (0x0300 <= cp <= 0x036F)
        or (0x1DC0 <= cp <= 0x1DFF)
        or (0x20D0 <= cp <= 0x20FF)
        or (0xFE20 <= cp <= 0xFE2F)
    ):
        return True
    return is_swift_identifier_head(c)


def is_swift_operator_head(c: str) -> bool:
    """Match Swift Lexical Structure `operator-head` (excluding `.`, handled separately)."""
    cp = ord(c)
    if cp < 0x80:
        return c in "/=-+!*%<>&|^~?"
    return (
        cp
        in {
            0x00A1,
            0x00A2,
            0x00A3,
            0x00A4,
            0x00A5,
            0x00A6,
            0x00A7,
            0x00A9,
            0x00AB,
            0x00AC,
            0x00AE,
            0x00B0,
            0x00B1,
            0x00B6,
            0x00BB,
            0x00BF,
            0x00D7,
            0x00F7,
            0x3030,
        }
        or (0x2016 <= cp <= 0x2017)
        or (0x2020 <= cp <= 0x2027)
        or (0x2030 <= cp <= 0x203E)
        or (0x2041 <= cp <= 0x2053)
        or (0x2055 <= cp <= 0x205E)
        or (0x2190 <= cp <= 0x23FF)
        or (0x2500 <= cp <= 0x2775)
        or (0x2794 <= cp <= 0x2BFF)
        or (0x2E00 <= cp <= 0x2E7F)
        or (0x3001 <= cp <= 0x3003)
        or (0x3008 <= cp <= 0x3020)
    )


def is_swift_operator_char(c: str) -> bool:
    """Match Swift Lexical Structure `operator-character`."""
    cp = ord(c)
    if (
        (0x0300 <= cp <= 0x036F)
        or (0x1DC0 <= cp <= 0x1DFF)
        or (0x20D0 <= cp <= 0x20FF)
        or (0xFE00 <= cp <= 0xFE0F)
        or (0xFE20 <= cp <= 0xFE2F)
        or (0xE0100 <= cp <= 0xE01EF)
    ):
        return True
    return is_swift_operator_head(c)


SWIFT_SIMPLE_ESCAPES = {
    "t": "\t",
    "n": "\n",
    "r": "\r",
    "0": "\0",
    "\\": "\\",
    '"': '"',
    "'": "'",
}


def tokenize_swift(
    source: str,
    string_literals: list[tuple[str, int]] | None = None,
    interpolation_lines: list[int] | None = None,
    emit_str_tokens: bool = False,
) -> list[tuple[str, str, int]]:
    """Lex Swift source into (kind, text, lineno), skipping comments and string text
    while still lexing expressions inside string interpolations. When `string_literals`
    is provided, appends decoded (literal_text, start_lineno) pairs without joining
    across string interpolations. When `interpolation_lines` is provided, records the
    line number of each string interpolation. When `emit_str_tokens` is True, static
    string literals without interpolations are emitted as `('str', decoded_text, start_lineno)`."""
    tokens: list[tuple[str, str, int]] = []
    n = len(source)
    i = 1 if source.startswith("\ufeff") else 0
    lineno = 1

    def finalize_multiline_segment(
        raw_items: list[tuple[str, str]], close_indent: str
    ) -> str:
        # Strip Swift multiline opening physical newline and closing-delimiter indentation
        # using typed markers (`phys_nl`, `cont`, `text`) so NO Unicode character (`\u{1}`,
        # `\u{2}`, `\n`, etc.) can ever collide with line-break or continuation tracking.
        items = list(raw_items)
        if items and items[0][0] == "phys_nl":
            items = items[1:]
        # Strip trailing `phys_nl` + closing delimiter indentation if present.
        if items:
            # Find last `phys_nl` or `cont`
            last_break = -1
            for bi in range(len(items) - 1, -1, -1):
                if items[bi][0] in {"phys_nl", "cont"}:
                    last_break = bi
                    break
            if last_break >= 0 and items[last_break][0] == "phys_nl":
                tail_text = "".join(t for k, t in items[last_break + 1 :] if k == "text")
                if tail_text == close_indent:
                    items = items[:last_break]

        # Split into physical runs separated by `phys_nl` or `cont`, strip `close_indent`
        # from the start of each physical run, and rejoin with "\n" / "".
        out: list[str] = []
        run_chars: list[str] = []

        def flush_run(sep: str) -> None:
            line_str = "".join(run_chars)
            run_chars.clear()
            if close_indent and line_str.startswith(close_indent):
                line_str = line_str[len(close_indent) :]
            out.append(line_str)
            if sep:
                out.append(sep)

        for kind_it, val_it in items:
            if kind_it == "phys_nl":
                flush_run("\n")
            elif kind_it == "cont":
                flush_run("")
            else:
                run_chars.append(val_it)
        flush_run("")
        return "".join(out)

    def consume_string(hashes: int, multiline: bool) -> tuple[str | None, int]:
        nonlocal i, lineno
        outer_start_line = lineno
        start_line = lineno
        collect = string_literals is not None or emit_str_tokens
        segments: list[tuple[list[tuple[str, str]], int]] | None = [] if collect else None
        parts: list[tuple[str, str]] | None = [] if collect else None
        had_interp = False
        close_delim = ('"""' if multiline else '"') + ("#" * hashes)
        esc_prefix = "\\" + ("#" * hashes)
        while i < n:
            if source.startswith(close_delim, i):
                close_pos = i
                i += len(close_delim)
                if parts is not None and segments is not None:
                    segments.append((parts, start_line))
                    finalized: list[tuple[str, int]] = []
                    if multiline:
                        ls = close_pos
                        while ls > 0 and source[ls - 1] in SWIFT_HORIZ_WHITESPACE:
                            ls -= 1
                        close_indent = source[ls:close_pos]
                        for raw_seg, seg_line in segments:
                            finalized.append(
                                (finalize_multiline_segment(raw_seg, close_indent), seg_line)
                            )
                    else:
                        for raw_seg, seg_line in segments:
                            finalized.append(("".join(t for _, t in raw_seg), seg_line))
                    if string_literals is not None:
                        string_literals.extend(finalized)
                    if not had_interp and len(finalized) == 1:
                        return finalized[0][0], outer_start_line
                return None, outer_start_line
            if source.startswith(esc_prefix, i):
                after_esc = i + len(esc_prefix)
                if after_esc < n and source[after_esc] == "(":
                    had_interp = True
                    if interpolation_lines is not None:
                        interpolation_lines.append(lineno)
                    # Flush current literal segment before interpolation so fragments
                    # around `\(...)` are never falsely concatenated into one literal.
                    if parts is not None and segments is not None:
                        if parts:
                            segments.append((parts, start_line))
                        parts = []
                    i = after_esc + 1
                    tokens.append(("punct", "(", lineno))
                    lex_code(stop_on_close_paren=True)
                    start_line = lineno
                    continue
                # Multiline string line continuation: `\` + optional horizontal whitespace + newline
                if multiline:
                    k = after_esc
                    while k < n and source[k] in SWIFT_HORIZ_WHITESPACE:
                        k += 1
                    if k < n and source[k] in "\r\n":
                        if source[k] == "\r" and k + 1 < n and source[k + 1] == "\n":
                            i = k + 2
                        else:
                            i = k + 1
                        lineno += 1
                        if parts is not None:
                            parts.append(("cont", ""))
                        continue
                # Escaped character inside string literal
                i = after_esc
                if i < n:
                    if source[i] == "u" and i + 1 < n and source[i + 1] == "{":
                        close_brace = source.find("}", i + 2)
                        if close_brace != -1 and parts is not None:
                            hex_digits = source[i + 2 : close_brace]
                            if 1 <= len(hex_digits) <= 8 and all(
                                c in "0123456789abcdefABCDEF" for c in hex_digits
                            ):
                                try:
                                    parts.append(("text", chr(int(hex_digits, 16))))
                                    i = close_brace + 1
                                    continue
                                except ValueError:
                                    pass
                    if source[i] == "\n" or (source[i] == "\r" and (i + 1 >= n or source[i + 1] != "\n")):
                        lineno += 1
                    elif parts is not None:
                        parts.append(("text", SWIFT_SIMPLE_ESCAPES.get(source[i], source[i])))
                    i += 1
                continue
            ch = source[i]
            if ch == "\r" and i + 1 < n and source[i + 1] == "\n":
                lineno += 1
                if parts is not None:
                    parts.append(("phys_nl", "\n") if multiline else ("text", "\r\n"))
                i += 2
                continue
            if ch == "\n" or ch == "\r":
                lineno += 1
                if parts is not None:
                    parts.append(("phys_nl", "\n") if multiline else ("text", ch))
                i += 1
                continue
            if parts is not None:
                parts.append(("text", ch))
            i += 1
        if parts is not None and segments is not None and string_literals is not None:
            segments.append((parts, start_line))
            for raw_seg, seg_line in segments:
                string_literals.append(("".join(t for _, t in raw_seg), seg_line))
        return None, outer_start_line

    def consume_extended_regex(hashes: int) -> None:
        nonlocal i, lineno
        close_delim = "/" + ("#" * hashes)
        while i < n:
            if source[i] == "\\" and i + 1 < n:
                if source[i + 1] == "\n" or (
                    source[i + 1] == "\r" and (i + 2 >= n or source[i + 2] != "\n")
                ):
                    lineno += 1
                i += 2
                continue
            if source.startswith(close_delim, i):
                i += len(close_delim)
                return
            if source[i] == "\n" or (source[i] == "\r" and (i + 1 >= n or source[i + 1] != "\n")):
                lineno += 1
            i += 1

    BARE_REGEX_PREV_KEYWORDS = {
        "return",
        "case",
        "in",
        "where",
        "try",
        "await",
        "throw",
        "if",
        "else",
        "while",
        "repeat",
        "guard",
        "switch",
        "do",
        "for",
        "let",
        "var",
        "yield",
        "consume",
        "copy",
        "borrowing",
        "consuming",
        "each",
        "any",
        "some",
        "as",
        "is",
        "unsafe",
        "sending",
    }

    def bare_regex_end(pos: int) -> int | None:
        """If `source[pos]` starts a syntactically valid SE-0354 bare regex `/.../` on a single line,
        return the index immediately after its closing `/`; otherwise return None.
        Per SE-0354, bare regex delimiters forbid ASCII horizontal whitespace (` `, `\\t`, `\\v`, `\\f`)
        at the opening/closing boundary (NOT U+00A0 NBSP or U+0000 NUL), and unescaped `/` always
        terminates the bare regex (even inside `[...]`, `(?#...)`, or `\\Q...\\E`)."""
        if pos + 1 >= n or source[pos + 1] in " \t\x0b\x0c\r\n/":
            return None
        j = pos + 1
        last_was_escaped = False
        while j < n:
            c = source[j]
            if c in "\r\n":
                return None
            if c == "\\" and j + 1 < n and source[j + 1] not in "\r\n":
                last_was_escaped = True
                j += 2
                continue
            if c == "/":
                if not last_was_escaped and source[j - 1] in " \t\x0b\x0c":
                    return None
                return j + 1
            last_was_escaped = False
            j += 1
        return None

    def try_consume_bare_regex() -> bool:
        """Consume a Swift SE-0354 bare regex literal `/.../` on a single line."""
        nonlocal i
        # `/` is division after an operand token on the same line, not a bare regex literal.
        # `?` is allowed because ternary `cond ? /a/ : /b/` and `try? /a/` take a regex operand.
        # Prefix `!` (`!/regex/`, `try! /a/`) is distinct from `postfix_bang` (`x! / 2`).
        if tokens:
            prev_kind, prev_text, prev_line = tokens[-1]
            if prev_line == lineno:
                if prev_kind in {"backtick_ident", "other", "postfix_bang", "postfix_op"}:
                    return False
                if prev_kind == "ident" and prev_text not in BARE_REGEX_PREV_KEYWORDS:
                    return False
                if prev_kind == "punct" and prev_text in {")", "]", "}"}:
                    return False
        end_idx = bare_regex_end(i)
        if end_idx is None:
            return False
        i = end_idx
        return True

    def is_prefix_op_pos(start: int, first_ch: str, prev_was_trivia: bool) -> bool:
        """True when an operator starting at `start` is in prefix (or `try?`/`try!`) position
        where SE-0354 splits an immediately following bare regex literal `/.../`."""
        if prev_was_trivia or start == 0 or source[start - 1] in "([{,:;?":
            return True
        if (
            first_ch in {"?", "!"}
            and tokens
            and tokens[-1][0] == "ident"
            and tokens[-1][1] == "try"
            and tokens[-1][2] == lineno
        ):
            return True
        return False

    def is_left_bound(start: int, prev_was_trivia: bool) -> bool:
        return not prev_was_trivia and start > 0 and source[start - 1] not in "([{,:;"

    def op_token_kind(op_text: str, left_bound: bool, end_pos: int) -> str:
        if op_text in {"=", "->"}:
            return "op"
        right_bound = (
            end_pos < n
            and source[end_pos] not in SWIFT_WHITESPACE
            and source[end_pos] not in ")]}:;,"
            and not source.startswith("//", end_pos)
            and not source.startswith("/*", end_pos)
        )
        return "postfix_op" if (left_bound and not right_bound) else "op"

    def lex_code(stop_on_close_paren: bool = False) -> None:
        nonlocal i, lineno
        paren_depth = 0
        had_trivia = True

        def emit(kind: str, text: str, line: int) -> None:
            nonlocal had_trivia
            tokens.append((kind, text, line))
            had_trivia = False

        while i < n:
            ch = source[i]
            nxt = source[i + 1] if i + 1 < n else ""

            # Whitespace (Swift Lexical Structure: space, tab, CR, LF, VT, FF, NUL, NBSP)
            if ch in SWIFT_WHITESPACE:
                if ch == "\n" or (ch == "\r" and nxt != "\n"):
                    lineno += 1
                i += 1
                had_trivia = True
                continue

            # Line comment (ends at LF or CR; counts as whitespace trivia in Swift)
            if ch == "/" and nxt == "/":
                i += 2
                while i < n and source[i] not in "\r\n":
                    i += 1
                had_trivia = True
                continue

            # Nested block comment (counts as whitespace trivia in Swift)
            if ch == "/" and nxt == "*":
                i += 2
                depth = 1
                while i < n and depth > 0:
                    c0 = source[i]
                    c1 = source[i + 1] if i + 1 < n else ""
                    if c0 == "/" and c1 == "*":
                        depth += 1
                        i += 2
                    elif c0 == "*" and c1 == "/":
                        depth -= 1
                        i += 2
                    else:
                        if c0 == "\n" or (c0 == "\r" and c1 != "\n"):
                            lineno += 1
                        i += 1
                had_trivia = True
                continue

            # Bare regex literal `/.../`
            if ch == "/" and try_consume_bare_regex():
                emit("other", "/regex/", lineno)
                continue

            # String literal or extended regex literal (optional raw #...# prefix)
            if ch == "#" or ch == '"':
                j = i
                while j < n and source[j] == "#":
                    j += 1
                hashes = j - i
                if hashes > 0 and j < n and source[j] == "/":
                    i = j + 1
                    consume_extended_regex(hashes)
                    emit("other", "#/regex/#", lineno)
                    continue
                if j < n and source[j] == '"':
                    is_multiline = False
                    if source.startswith('"""', j):
                        k = j + 3
                        while k < n and source[k] in SWIFT_HORIZ_WHITESPACE:
                            k += 1
                        if k < n and source[k] in "\r\n":
                            is_multiline = True
                    if is_multiline:
                        i = j + 3
                        decoded_str, str_line = consume_string(hashes, multiline=True)
                    else:
                        i = j + 1
                        decoded_str, str_line = consume_string(hashes, multiline=False)
                    if emit_str_tokens and decoded_str is not None:
                        emit("str", decoded_str, str_line)
                    else:
                        emit("other", '""', lineno)
                    continue

            # Backticked identifier
            if ch == "`":
                j = i + 1
                while j < n and source[j] not in "`\r\n":
                    j += 1
                if j < n and source[j] == "`":
                    inner = source[i + 1 : j]
                    emit("backtick_ident", inner, lineno)
                    i = j + 1
                    continue

            # Dollar-prefixed identifier ($0, $import, projected property wrapper values)
            if ch == "$":
                start = i
                i += 1
                while i < n and is_swift_identifier_char(source[i]):
                    i += 1
                emit("other", source[start:i], lineno)
                continue

            # Regular identifier / keyword (Swift Lexical Structure Unicode ranges + combining marks)
            if is_swift_identifier_head(ch):
                start = i
                i += 1
                while i < n and is_swift_identifier_char(source[i]):
                    i += 1
                emit("ident", source[start:i], lineno)
                continue

            # Numeric literal
            if ch.isascii() and ch.isdigit():
                start = i
                i += 1
                while i < n and (source[i].isalnum() or source[i] == "_"):
                    i += 1
                emit("other", source[start:i], lineno)
                continue

            # Track parens inside string interpolation
            if stop_on_close_paren:
                if ch == "(":
                    paren_depth += 1
                elif ch == ")":
                    if paren_depth == 0:
                        emit("punct", ")", lineno)
                        i += 1
                        return
                    paren_depth -= 1

            if ch == "!":
                prefix_op = is_prefix_op_pos(i, ch, had_trivia)
                left_bound = is_left_bound(i, had_trivia)
                if (
                    i + 1 < n
                    and not source.startswith("//", i + 1)
                    and not source.startswith("/*", i + 1)
                    and not (prefix_op and source[i + 1] == "/" and bare_regex_end(i + 1) is not None)
                    and is_swift_operator_char(source[i + 1])
                ):
                    start = i
                    i += 1
                    while i < n:
                        if source.startswith("//", i) or source.startswith("/*", i):
                            break
                        if prefix_op and source[i] == "/" and bare_regex_end(i) is not None:
                            break
                        if is_swift_operator_char(source[i]):
                            i += 1
                        else:
                            break
                    op_text = source[start:i]
                    emit(op_token_kind(op_text, left_bound, i), op_text, lineno)
                    continue
                # Postfix `!` (force-unwrap) is directly attached to an operand on its left (`x!`),
                # whereas prefix `!` (`!/regex/`) and `as!`/`try!` stay `punct`.
                attached_left = not had_trivia and i > 0
                is_as_or_try_prev = (
                    bool(tokens)
                    and tokens[-1][0] == "ident"
                    and tokens[-1][1] in {"as", "try"}
                    and not (len(tokens) >= 2 and tokens[-2][0] == "punct" and tokens[-2][1] == ".")
                )
                if (
                    attached_left
                    and tokens
                    and tokens[-1][2] == lineno
                    and (
                        tokens[-1][0] in {"backtick_ident", "other"}
                        or (tokens[-1][0] == "ident" and not is_as_or_try_prev)
                        or (tokens[-1][0] == "punct" and tokens[-1][1] in {")", "]", "}"})
                    )
                ):
                    emit("postfix_bang", "!", lineno)
                else:
                    emit("punct", "!", lineno)
                i += 1
                continue

            if ch == "?":
                prefix_op = is_prefix_op_pos(i, ch, had_trivia)
                left_bound = is_left_bound(i, had_trivia)
                if (
                    i + 1 < n
                    and not source.startswith("//", i + 1)
                    and not source.startswith("/*", i + 1)
                    and not (prefix_op and source[i + 1] == "/" and bare_regex_end(i + 1) is not None)
                    and is_swift_operator_char(source[i + 1])
                ):
                    start = i
                    i += 1
                    while i < n:
                        if source.startswith("//", i) or source.startswith("/*", i):
                            break
                        if prefix_op and source[i] == "/" and bare_regex_end(i) is not None:
                            break
                        if is_swift_operator_char(source[i]):
                            i += 1
                        else:
                            break
                    op_text = source[start:i]
                    emit(op_token_kind(op_text, left_bound, i), op_text, lineno)
                    continue
                # Postfix `?` (optional pattern `case let x?:`, optional chaining `x?.y`, optional type `T?`)
                # is attached to an operand on its left, whereas ternary `?`, `try?`, and `as?` stay `punct`.
                attached_left = not had_trivia and i > 0
                is_as_or_try_prev = (
                    bool(tokens)
                    and tokens[-1][0] == "ident"
                    and tokens[-1][1] in {"as", "try"}
                    and not (len(tokens) >= 2 and tokens[-2][0] == "punct" and tokens[-2][1] == ".")
                )
                if (
                    attached_left
                    and tokens
                    and tokens[-1][2] == lineno
                    and (
                        tokens[-1][0] in {"backtick_ident", "other"}
                        or (tokens[-1][0] == "ident" and not is_as_or_try_prev)
                        or (tokens[-1][0] == "punct" and tokens[-1][1] in {")", "]", "}"})
                    )
                ):
                    emit("postfix_qmark", "?", lineno)
                else:
                    emit("punct", "?", lineno)
                i += 1
                continue

            # Coalesce Swift multi-character operators per Swift Lexical Structure:
            # - An operator starting with `.` may contain `.` or any Swift operator char
            #   (e.g. `...`, `..<`, `.+.`, `.⊕.`, `.?.`, `.!.`); a lone `.` remains `("punct", ".")`.
            # - An operator not starting with `.` cannot contain `.` (so `x=.import` keeps `.` separate).
            if ch == ".":
                prefix_op = is_prefix_op_pos(i, ch, had_trivia)
                left_bound = is_left_bound(i, had_trivia)
                if (
                    i + 1 < n
                    and not source.startswith("//", i + 1)
                    and not source.startswith("/*", i + 1)
                    and not (prefix_op and source[i + 1] == "/" and bare_regex_end(i + 1) is not None)
                    and (source[i + 1] == "." or is_swift_operator_char(source[i + 1]))
                ):
                    start = i
                    i += 1
                    while i < n:
                        if source.startswith("//", i) or source.startswith("/*", i):
                            break
                        if prefix_op and source[i] == "/" and bare_regex_end(i) is not None:
                            break
                        if source[i] == "." or is_swift_operator_char(source[i]):
                            i += 1
                        else:
                            break
                    op_text = source[start:i]
                    emit(op_token_kind(op_text, left_bound, i), op_text, lineno)
                    continue
                emit("punct", ".", lineno)
                i += 1
                continue

            if is_swift_operator_head(ch):
                prefix_op = is_prefix_op_pos(i, ch, had_trivia)
                left_bound = is_left_bound(i, had_trivia)
                start = i
                i += 1
                while i < n:
                    if source.startswith("//", i) or source.startswith("/*", i):
                        break
                    if prefix_op and source[i] == "/" and bare_regex_end(i) is not None:
                        break
                    if is_swift_operator_char(source[i]):
                        i += 1
                    else:
                        break
                op_text = source[start:i]
                emit(op_token_kind(op_text, left_bound, i), op_text, lineno)
                continue

            emit("punct", ch, lineno)
            i += 1

    lex_code(stop_on_close_paren=False)
    return tokens


def load_yaml_file(path: str) -> object:
    """Parse YAML via PyYAML or Ruby stdlib YAML; fail closed if neither is available or YAML is invalid."""
    try:
        import yaml  # type: ignore

        with open(path, "r", encoding="utf-8") as fh:
            return yaml.safe_load(fh)
    except ImportError:
        pass
    except Exception as exc:
        raise RuntimeError(f"Failed to parse YAML {path}: {exc}") from exc

    proc = subprocess.run(
        [
            "ruby",
            "-ryaml",
            "-rjson",
            "-e",
            "data = YAML.safe_load(File.read(ARGV[0]), aliases: true); puts JSON.generate(data)",
            path,
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Failed to parse YAML {path} (install PyYAML or ruby): {proc.stderr.strip()}"
        )
    return json.loads(proc.stdout)


def resolve_compiled_swift_via_xcodegen(
    project_yml_path: str, target_names: list[str], parsed_spec: dict | None = None
) -> list[str]:
    """Generate a temporary .xcodeproj in an isolated temp dir from a stripped spec
    (no Info.plist / entitlements / script side effects into the checkout) and read
    authoritative PBXSourcesBuildPhase + PBXFileSystemSynchronizedRootGroup Swift files via plutil."""
    if not shutil.which("plutil"):
        raise RuntimeError(
            f"XcodeGen source filters (includes/excludes) in {project_yml_path} require plutil on PATH."
        )
    spec_dir = os.path.dirname(os.path.abspath(project_yml_path))
    if parsed_spec is None:
        proc_dump = subprocess.run(
            ["xcodegen", "dump", "--spec", project_yml_path, "--type", "parsed-json"],
            cwd=spec_dir,
            capture_output=True,
            text=True,
            check=False,
        )
        if proc_dump.returncode != 0:
            raise RuntimeError(
                f"xcodegen dump failed for {project_yml_path}: {proc_dump.stderr.strip() or proc_dump.stdout.strip()}"
            )
        parsed_spec = json.loads(proc_dump.stdout)

    targets_all = parsed_spec.get("targets") if isinstance(parsed_spec, dict) else None
    if not isinstance(targets_all, dict):
        return []

    target_set = set(target_names)
    stripped_targets: dict[str, dict] = {}
    for tname, tcfg in targets_all.items():
        if tname not in target_set or not isinstance(tcfg, dict):
            continue
        raw_sources = tcfg.get("sources") or []
        src_entries = raw_sources if isinstance(raw_sources, list) else [raw_sources]
        norm_sources: list[dict] = []
        for entry in src_entries:
            if isinstance(entry, str) and entry:
                p = entry
                abs_p = p if os.path.isabs(p) else os.path.normpath(os.path.join(spec_dir, p))
                norm_sources.append({"path": abs_p})
            elif isinstance(entry, dict) and isinstance(entry.get("path"), str) and entry["path"]:
                copied = dict(entry)
                p = entry["path"]
                abs_p = p if os.path.isabs(p) else os.path.normpath(os.path.join(spec_dir, p))
                if copied.get("optional") is True and not os.path.exists(abs_p):
                    continue
                copied["path"] = abs_p
                norm_sources.append(copied)
        stripped_targets[tname] = {
            "type": tcfg.get("type") or "application",
            "platform": tcfg.get("platform") or "iOS",
            "sources": norm_sources,
        }

    if not stripped_targets:
        return []

    minimal_spec: dict[str, object] = {
        "name": parsed_spec.get("name") or "ArchCheckTemp",
        "targets": stripped_targets,
    }
    # `xcodegen dump --type parsed-json` omits some spec options such as `defaultSourceDirectoryType`;
    # read merged options from `--type json` (stripping hook commands so generation has zero side effects).
    proc_raw = subprocess.run(
        ["xcodegen", "dump", "--spec", project_yml_path, "--type", "json"],
        cwd=spec_dir,
        capture_output=True,
        text=True,
        check=False,
    )
    raw_options = None
    if proc_raw.returncode == 0:
        try:
            raw_spec = json.loads(proc_raw.stdout)
            if isinstance(raw_spec, dict) and isinstance(raw_spec.get("options"), dict):
                raw_options = raw_spec["options"]
        except ValueError:
            raw_options = None
    if raw_options is None and isinstance(parsed_spec.get("options"), dict):
        raw_options = parsed_spec["options"]
    if isinstance(raw_options, dict):
        safe_options = {
            k: v
            for k, v in raw_options.items()
            if k not in {"preGenCommand", "postGenCommand"} and v is not None
        }
        if safe_options:
            minimal_spec["options"] = safe_options

    with tempfile.TemporaryDirectory() as out_dir:
        min_spec_path = os.path.join(out_dir, "minimal-spec.json")
        with open(min_spec_path, "w", encoding="utf-8") as fh:
            json.dump(minimal_spec, fh)
        proc = subprocess.run(
            [
                "xcodegen",
                "generate",
                "--spec",
                min_spec_path,
                "--project",
                out_dir,
                "--project-root",
                out_dir,
            ],
            cwd=out_dir,
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(
                f"xcodegen generate failed for {project_yml_path}: {proc.stderr.strip() or proc.stdout.strip()}"
            )
        projs = [x for x in sorted(os.listdir(out_dir)) if x.endswith(".xcodeproj")]
        if not projs:
            raise RuntimeError(f"xcodegen generate produced no .xcodeproj for {project_yml_path}.")
        pbx_path = os.path.join(out_dir, projs[0], "project.pbxproj")
        p_plutil = subprocess.run(
            ["plutil", "-convert", "json", "-o", "-", pbx_path],
            capture_output=True,
            text=True,
            check=False,
        )
        if p_plutil.returncode != 0:
            raise RuntimeError(f"plutil failed on generated {pbx_path}: {p_plutil.stderr.strip()}")
        data = json.loads(p_plutil.stdout)

        objs = data.get("objects", {})
        root_obj = objs.get(data.get("rootObject", ""), {})
        main_group_id = root_obj.get("mainGroup")
        parent_of: dict[str, str] = {}
        for oid, obj in objs.items():
            if obj.get("isa") == "PBXGroup":
                for child_id in obj.get("children", []):
                    parent_of[child_id] = oid

        def resolve_ref_path(ref_id: str) -> str:
            parts: list[str] = []
            cur: str | None = ref_id
            while cur:
                obj = objs.get(cur, {})
                if obj.get("path"):
                    parts.append(obj["path"])
                source_tree = obj.get("sourceTree")
                if source_tree == "<absolute>":
                    break
                if source_tree == "SOURCE_ROOT":
                    break
                cur = parent_of.get(cur)
                if cur == main_group_id:
                    mg = objs.get(main_group_id, {})
                    if mg.get("path"):
                        parts.append(mg["path"])
                    break
            parts.reverse()
            full = os.path.join(*parts) if parts else ""
            if not os.path.isabs(full):
                full = os.path.normpath(os.path.join(out_dir, full))
            return os.path.normpath(full)

        swift_files: list[str] = []
        seen: set[str] = set()
        for target_oid, obj in objs.items():
            if obj.get("isa") != "PBXNativeTarget" or obj.get("name") not in target_set:
                continue
            for bp_id in obj.get("buildPhases", []):
                bp = objs.get(bp_id, {})
                if bp.get("isa") == "PBXSourcesBuildPhase":
                    for bf_id in bp.get("files", []):
                        bf = objs.get(bf_id, {})
                        ref_id = bf.get("fileRef")
                        if not ref_id:
                            continue
                        resolved = resolve_ref_path(ref_id)
                        if resolved.endswith(".swift") and resolved not in seen:
                            seen.add(resolved)
                            swift_files.append(resolved)
            for sync_id in obj.get("fileSystemSynchronizedGroups", []):
                sync_obj = objs.get(sync_id, {})
                if sync_obj.get("isa") != "PBXFileSystemSynchronizedRootGroup":
                    continue
                sync_root = resolve_ref_path(sync_id)

                def norm_sync_rel(raw_path: object) -> str:
                    s = str(raw_path).replace("\\", "/")
                    while s.startswith("./"):
                        s = s[2:]
                    return s

                excluded_rel: set[str] = set()
                for exc_id in sync_obj.get("exceptions", []):
                    exc_obj = objs.get(exc_id, {})
                    if (
                        exc_obj.get("isa") == "PBXFileSystemSynchronizedBuildFileExceptionSet"
                        and exc_obj.get("target") == target_oid
                    ):
                        for rel_ex in exc_obj.get("membershipExceptions", []):
                            excluded_rel.add(norm_sync_rel(rel_ex))
                explicit_folders: set[str] = {
                    norm_sync_rel(ef).rstrip("/")
                    for ef in sync_obj.get("explicitFolders", [])
                    if norm_sync_rel(ef).rstrip("/")
                }
                if os.path.isdir(sync_root):
                    for walk_root, dirnames, files in os.walk(sync_root):
                        dirnames.sort()
                        for fname in sorted(files):
                            if not fname.endswith(".swift"):
                                continue
                            fpath = os.path.normpath(os.path.join(walk_root, fname))
                            rel_posix = os.path.relpath(fpath, sync_root).replace(os.sep, "/")
                            if (
                                rel_posix in excluded_rel
                                or any(rel_posix.startswith(ex.rstrip("/") + "/") for ex in excluded_rel)
                                or any(rel_posix == ef or rel_posix.startswith(ef + "/") for ef in explicit_folders)
                            ):
                                continue
                            if fpath not in seen:
                                seen.add(fpath)
                                swift_files.append(fpath)
        return sorted(swift_files)


def extract_sources_from_targets_dict(
    targets: object, spec_label: str, allow_modifiers: bool = False
) -> dict[str, list[tuple[str, bool]]]:
    """Return mapping of target -> list of (path, is_optional).
    Matches XcodeGen's strict Bool check for `optional` and fails closed in YAML fallback
    on `$` substitutions, `:REPLACE` modifiers, `includes`/`excludes` filters, `type`,
    `explicitFolders`, and `buildPhase`."""
    if targets is None:
        return {}
    if not isinstance(targets, dict):
        raise RuntimeError(f"Expected 'targets' mapping in {spec_label}.")
    result: dict[str, list[tuple[str, bool]]] = {}
    for raw_target_name, target_cfg in targets.items():
        target_name = str(raw_target_name)
        if not allow_modifiers and ":REPLACE" in target_name:
            raise RuntimeError(
                f"XcodeGen merge modifier '{target_name}' in {spec_label} requires xcodegen CLI."
            )
        if not isinstance(target_cfg, dict):
            continue
        if not allow_modifiers:
            for key in target_cfg:
                if isinstance(key, str) and ":REPLACE" in key:
                    raise RuntimeError(
                        f"XcodeGen merge modifier '{key}' on target '{target_name}' in {spec_label} requires xcodegen CLI."
                    )
        raw_sources = target_cfg.get("sources")
        if raw_sources is None:
            result[target_name] = []
            continue
        entries = raw_sources if isinstance(raw_sources, list) else [raw_sources]
        paths: list[tuple[str, bool]] = []
        for entry in entries:
            if isinstance(entry, str) and entry:
                src_path = entry
                is_optional = False
            elif isinstance(entry, dict) and isinstance(entry.get("path"), str) and entry["path"]:
                src_path = entry["path"]
                # Match XcodeGen: only YAML Boolean `true` marks a source optional (quoted "false"/"true" is not Bool).
                is_optional = entry.get("optional") is True
                if not allow_modifiers:
                    raw_inc = entry.get("includes")
                    raw_exc = entry.get("excludes")
                    if (raw_inc is not None and raw_inc != []) or (raw_exc is not None and raw_exc != []):
                        raise RuntimeError(
                            f"XcodeGen source filters (includes/excludes) on '{src_path}' "
                            f"under targets.{target_name}.sources in {spec_label} require xcodegen CLI."
                        )
                    if entry.get("type") not in {None, "group"}:
                        raise RuntimeError(
                            f"XcodeGen source type '{entry.get('type')}' on '{src_path}' "
                            f"under targets.{target_name}.sources in {spec_label} requires xcodegen CLI."
                        )
                    raw_ef = entry.get("explicitFolders")
                    if raw_ef is not None and raw_ef != []:
                        raise RuntimeError(
                            f"XcodeGen explicitFolders on '{src_path}' "
                            f"under targets.{target_name}.sources in {spec_label} require xcodegen CLI."
                        )
                    if entry.get("buildPhase") is not None:
                        raise RuntimeError(
                            f"XcodeGen buildPhase override on '{src_path}' "
                            f"under targets.{target_name}.sources in {spec_label} requires xcodegen CLI."
                        )
            else:
                raise RuntimeError(
                    f"Unsupported source entry {entry!r} under targets.{target_name}.sources in {spec_label}."
                )
            if not allow_modifiers and "$" in src_path:
                raise RuntimeError(
                    f"XcodeGen variable substitution in source path '{src_path}' "
                    f"under targets.{target_name}.sources in {spec_label} requires xcodegen CLI."
                )
            paths.append((src_path, is_optional))
        result[target_name] = paths
    return result


def parse_project_target_sources_via_yaml(
    project_yml_path: str,
) -> dict[str, list[tuple[str, bool]]]:
    """Parse a standalone project.yml via YAML when xcodegen CLI is unavailable.
    Fails closed on XcodeGen composition/filter/membership features (`include`, `targetTemplates`,
    `templates`, `:REPLACE`, `$` substitutions, `includes`/`excludes`, non-group `type`,
    `explicitFolders`, `buildPhase`, and `options.defaultSourceDirectoryType`)."""
    parsed = load_yaml_file(project_yml_path)
    if not isinstance(parsed, dict):
        raise RuntimeError(f"Expected YAML mapping at root of {project_yml_path}.")

    for key in parsed:
        if isinstance(key, str) and ":REPLACE" in key:
            raise RuntimeError(
                f"XcodeGen merge modifier '{key}' in {project_yml_path} requires xcodegen CLI."
            )
    if parsed.get("include") is not None:
        raise RuntimeError(
            f"XcodeGen 'include' in {project_yml_path} requires xcodegen CLI to resolve target sources safely."
        )
    if parsed.get("targetTemplates"):
        raise RuntimeError(
            f"XcodeGen 'targetTemplates' in {project_yml_path} requires xcodegen CLI."
        )
    raw_opts = parsed.get("options")
    if isinstance(raw_opts, dict) and raw_opts.get("defaultSourceDirectoryType") not in {None, "group"}:
        raise RuntimeError(
            f"XcodeGen options.defaultSourceDirectoryType='{raw_opts.get('defaultSourceDirectoryType')}' "
            f"in {project_yml_path} requires xcodegen CLI."
        )
    targets_raw = parsed.get("targets")
    if isinstance(targets_raw, dict):
        for tname, tcfg in targets_raw.items():
            if isinstance(tcfg, dict) and (tcfg.get("templates") or tcfg.get("templateAttributes")):
                raise RuntimeError(
                    f"XcodeGen target templates on '{tname}' in {project_yml_path} require xcodegen CLI."
                )

    return extract_sources_from_targets_dict(targets_raw, project_yml_path, allow_modifiers=False), parsed


def parse_project_target_sources(
    project_yml_path: str, use_xcodegen: bool = True
) -> tuple[dict[str, list[tuple[str, bool]]], dict | None, bool]:
    """Resolve XcodeGen target sources via `xcodegen dump --type parsed-json` when available,
    falling back to standalone YAML parsing (failing closed on composition/filter features).
    Returns (target_sources, parsed_spec_or_none, resolved_via_xcodegen)."""
    if not os.path.isfile(project_yml_path):
        return {}, None, False

    repo_root_dir = os.path.dirname(os.path.abspath(project_yml_path))
    if use_xcodegen and shutil.which("xcodegen"):
        proc = subprocess.run(
            ["xcodegen", "dump", "--spec", project_yml_path, "--type", "parsed-json"],
            cwd=repo_root_dir,
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(
                f"xcodegen dump failed for {project_yml_path}: {proc.stderr.strip() or proc.stdout.strip()}"
            )
        parsed = json.loads(proc.stdout)
        if not isinstance(parsed, dict):
            raise RuntimeError(f"Unexpected xcodegen dump payload for {project_yml_path}.")
        return (
            extract_sources_from_targets_dict(parsed.get("targets"), project_yml_path, allow_modifiers=True),
            parsed,
            True,
        )

    sources, parsed_yaml = parse_project_target_sources_via_yaml(project_yml_path)
    return sources, parsed_yaml, False


def scan_nested_macbridge_values(obj: object, path_label: str, issues: list[str]) -> None:
    """Recursively scan parsed manifest/spec data for retired Mac Bridge names or metadata."""
    if isinstance(obj, dict):
        for k, v in obj.items():
            key_str = str(k)
            child_path = f"{path_label}.{key_str}" if path_label else key_str
            if "macbridge" in key_str.lower():
                issues.append(
                    f"project.yml ({child_path}): retired Mac Bridge key '{key_str}' cannot be declared (ADR-0013)."
                )
            scan_nested_macbridge_values(v, child_path, issues)
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            scan_nested_macbridge_values(item, f"{path_label}[{idx}]", issues)
    elif isinstance(obj, str) and "macbridge" in obj.lower():
        issues.append(
            f"project.yml ({path_label}): retired Mac Bridge value '{obj}' cannot be declared (ADR-0013)."
        )


ALLOWED_INFO_SETTING_VARS = {
    "$(MARKETING_VERSION)",
    "$(CURRENT_PROJECT_VERSION)",
    "$(DEVELOPMENT_LANGUAGE)",
    "$(EXECUTABLE_NAME)",
    "$(PRODUCT_BUNDLE_IDENTIFIER)",
    "$(PRODUCT_NAME)",
}
EXTERNAL_PLIST_SETTING_KEYS = {"INFOPLIST_FILE", "PRODUCT_SETTINGS_PATH", "CODE_SIGN_ENTITLEMENTS"}
DISALLOWED_PLIST_PREPROCESS_KEYS = {
    "INFOPLIST_PREFIX_HEADER",
    "INFOPLIST_PREPROCESSOR_DEFINITIONS",
    "INFOPLIST_PREPROCESS",
}


def parse_xcodegen_bool(val: object, default: bool = True) -> bool:
    """Match XcodeGen 2.49.0 SpecFile boolean coercion for `enable` and `relativePaths`:
    actual Bool, else String coerced via NSString.boolValue (leading whitespace, then
    Y/y/T/t or optional +/- with leading zeroes followed by 1-9), YAML null -> False,
    other non-Bool/non-String types -> default."""
    if val is None:
        return False
    if isinstance(val, bool):
        return val
    if isinstance(val, str):
        return bool(re.match(r"^\s*(?:[YyTt]|[+-]?0*[1-9])", val))
    return default


def inspect_raw_xcodegen_env_vars(
    project_yml_path: str, issues: list[str]
) -> None:
    """Inspect raw project.yml (and any YAML `include:` files) BEFORE XcodeGen environment
    substitution so `${VAR}` / `$` keys, sources, schemes, dependencies, or settings cannot
    pass silently when an environment variable is unset (ADR-0013).
    Tracks visits by `(logical_path, current_base, parent_base)` and active cycles by
    `(real_file, real_current_base, real_parent_base)` so acyclic nested symlink aliases
    resolve their distinct include directories while true cycles fail closed."""
    if not os.path.isfile(project_yml_path):
        return
    visited_yaml: set[tuple[str, str, str]] = set()
    active_cycles: set[tuple[str, str, str]] = set()
    root_dir = os.path.dirname(os.path.abspath(project_yml_path))

    def scan_yaml_file(
        abs_yaml: str,
        current_base: str,
        parent_base: str,
        *,
        required: bool = False,
        depth: int = 0,
    ) -> None:
        norm_yaml = os.path.normpath(os.path.abspath(abs_yaml))
        norm_curr = os.path.normpath(os.path.abspath(current_base))
        norm_parent = os.path.normpath(os.path.abspath(parent_base))
        visit_key = (norm_yaml, norm_curr, norm_parent)
        rel_yaml = os.path.relpath(norm_yaml, root_dir)
        if depth > 64:
            issues.append(
                f"{rel_yaml}: XcodeGen `include` depth exceeded 64 and cannot be verified (ADR-0013)."
            )
            return
        if not os.path.isfile(norm_yaml):
            if required:
                issues.append(
                    f"{rel_yaml}: included XcodeGen spec does not exist and cannot be verified (ADR-0013)."
                )
            return
        real_yaml = os.path.realpath(norm_yaml)
        cycle_key = (real_yaml, os.path.realpath(norm_curr), os.path.realpath(norm_parent))
        if cycle_key in active_cycles:
            issues.append(
                f"{rel_yaml}: cyclic XcodeGen `include` cannot be verified (ADR-0013)."
            )
            return
        if visit_key in visited_yaml:
            return
        visited_yaml.add(visit_key)
        active_cycles.add(cycle_key)
        try:
            try:
                raw_spec = load_yaml_file(norm_yaml)
            except RuntimeError as exc:
                issues.append(
                    f"{rel_yaml}: failed to parse raw XcodeGen YAML for ADR-0013 inspection: {exc}"
                )
                return
            if not isinstance(raw_spec, dict):
                return

            # Follow `include:` entries (string or list of strings / dicts with `path:`).
            raw_inc = raw_spec.get("include")
            if raw_inc is not None:
                inc_items = raw_inc if isinstance(raw_inc, list) else [raw_inc]
                for inc_entry in inc_items:
                    if isinstance(inc_entry, str):
                        inc_path: object = inc_entry
                        inc_enabled = True
                        inc_rel = True
                    elif isinstance(inc_entry, dict):
                        inc_path = inc_entry.get("path")
                        inc_enabled = (
                            parse_xcodegen_bool(inc_entry["enable"], default=True)
                            if "enable" in inc_entry
                            else True
                        )
                        inc_rel = (
                            parse_xcodegen_bool(inc_entry["relativePaths"], default=True)
                            if "relativePaths" in inc_entry
                            else True
                        )
                    else:
                        issues.append(
                            f"{rel_yaml} (include): unsupported include entry '{inc_entry}' "
                            "cannot be verified (ADR-0013)."
                        )
                        continue
                    if not isinstance(inc_path, str) or not inc_path:
                        issues.append(
                            f"{rel_yaml} (include): non-string or empty include path '{inc_path}' "
                            "cannot be verified (ADR-0013)."
                        )
                        continue
                    if "$" in inc_path:
                        issues.append(
                            f"{rel_yaml} (include): environment-dependent include path '{inc_path}' "
                            "cannot be verified across environments (ADR-0013)."
                        )
                    elif inc_enabled:
                        if inc_rel:
                            child_yaml = os.path.normpath(os.path.join(norm_curr, inc_path))
                            child_curr = os.path.dirname(child_yaml)
                            child_parent = norm_curr
                        else:
                            child_yaml = os.path.normpath(os.path.join(norm_parent, inc_path))
                            child_curr = norm_parent
                            child_parent = norm_parent
                        scan_yaml_file(
                            child_yaml,
                            child_curr,
                            child_parent,
                            required=True,
                            depth=depth + 1,
                        )

            def walk_raw(obj: object, path: str, section: str) -> None:
                if isinstance(obj, dict):
                    for k, v in obj.items():
                        ks = str(k)
                        child = f"{path}.{ks}" if path else ks
                        if "$" in ks:
                            issues.append(
                                f"{rel_yaml} ({child}): environment/variable-dependent key '{ks}' "
                                "cannot be verified across environments (ADR-0013)."
                            )
                        next_sec = section
                        if ks in {"info", "entitlements"}:
                            next_sec = "info_or_ent"
                        elif ks == "properties" and section == "info_or_ent":
                            next_sec = "info_props"
                        elif section == "info_or_ent":
                            next_sec = ""
                        walk_raw(v, child, next_sec)
                elif isinstance(obj, list):
                    for idx, item in enumerate(obj):
                        walk_raw(item, f"{path}[{idx}]", section)
                elif isinstance(obj, str) and "$" in obj:
                    if section == "info_props" and obj.strip() in ALLOWED_INFO_SETTING_VARS:
                        return
                    issues.append(
                        f"{rel_yaml} ({path}): environment/variable-dependent value '{obj}' "
                        "cannot be verified across environments (ADR-0013)."
                    )

            walk_raw(raw_spec, "", "")
        finally:
            active_cycles.discard(cycle_key)

    abs_root_spec = os.path.abspath(project_yml_path)
    scan_yaml_file(abs_root_spec, root_dir, root_dir)


def inspect_xcodegen_build_settings(
    parsed_spec: dict,
    root_dir: str,
    issues: list[str],
) -> None:
    """Enforce static, directly verifiable build settings and plist inputs in project.yml
    for ADR-0013. Fails closed on external `configFiles` (.xcconfig), conditional build-setting
    selectors (`[...]`), `$` variable expansion in `settings`/`settingGroups` (and non-version `$`
    expansion in `info`/`entitlements`), preprocessed plists, and inspects any external plist
    referenced via `INFOPLIST_FILE` / `PRODUCT_SETTINGS_PATH` / `CODE_SIGN_ENTITLEMENTS` / `info.path`."""
    plist_refs: list[tuple[str, str, bool]] = []

    def walk(obj: object, path: str, section: str) -> None:
        if isinstance(obj, dict):
            for k, v in obj.items():
                ks = str(k)
                child = f"{path}.{ks}" if path else ks
                if ks == "configFiles" and v:
                    issues.append(
                        f"project.yml ({child}): external configFiles (.xcconfig) are disallowed "
                        "because indirect build settings cannot be statically verified for ADR-0013."
                    )
                    continue
                next_section = section
                if ks in {"settings", "settingGroups"}:
                    next_section = "settings"
                elif ks in {"info", "entitlements"}:
                    next_section = "info"
                if next_section == "settings" and "[" in ks and "]" in ks:
                    issues.append(
                        f"project.yml ({child}): conditional build-setting selector '{ks}' is disallowed "
                        "for ADR-0013 static verification."
                    )
                if next_section == "settings" and ks in DISALLOWED_PLIST_PREPROCESS_KEYS and v:
                    issues.append(
                        f"project.yml ({child}): preprocessed plist setting '{ks}' is disallowed "
                        "for ADR-0013 static verification."
                    )
                if next_section == "settings" and ks in EXTERNAL_PLIST_SETTING_KEYS and v is not None and v != "":
                    if isinstance(v, str):
                        plist_refs.append((child, v, True))
                    else:
                        issues.append(
                            f"project.yml ({child}): non-string plist setting {v!r} is disallowed "
                            "for ADR-0013 static verification."
                        )
                if next_section == "info" and ks == "path" and v is not None and v != "":
                    if isinstance(v, str):
                        plist_refs.append((child, v, False))
                    else:
                        issues.append(
                            f"project.yml ({child}): non-string info.path {v!r} is disallowed "
                            "for ADR-0013 static verification."
                        )
                walk(v, child, next_section)
        elif isinstance(obj, list):
            for idx, item in enumerate(obj):
                walk(item, f"{path}[{idx}]", section)
        elif isinstance(obj, str) and "$" in obj:
            if section == "settings":
                issues.append(
                    f"project.yml ({path}): variable-expanded build setting '{obj}' is disallowed "
                    "for ADR-0013 static verification."
                )
            elif section == "info" and obj.strip() not in ALLOWED_INFO_SETTING_VARS:
                issues.append(
                    f"project.yml ({path}): variable-expanded plist/entitlement value '{obj}' is disallowed "
                    "for ADR-0013 static verification."
                )

    walk(parsed_spec, "", "")

    def scan_plist_obj(obj: object, plist_label: str) -> None:
        if isinstance(obj, dict):
            for pk, pv in obj.items():
                pks = str(pk)
                child = f"{plist_label}.{pks}"
                if "macbridge" in pks.lower():
                    issues.append(
                        f"{child}: retired Mac Bridge key '{pks}' cannot appear in plist (ADR-0013)."
                    )
                scan_plist_obj(pv, child)
        elif isinstance(obj, list):
            for idx, item in enumerate(obj):
                scan_plist_obj(item, f"{plist_label}[{idx}]")
        elif isinstance(obj, str):
            if "macbridge" in obj.lower():
                issues.append(
                    f"{plist_label}: retired Mac Bridge value '{obj}' cannot appear in plist (ADR-0013)."
                )
            if "$" in obj and obj.strip() not in ALLOWED_INFO_SETTING_VARS:
                issues.append(
                    f"{plist_label}: variable-expanded plist value '{obj}' is disallowed for ADR-0013 static verification."
                )

    seen_plists: set[str] = set()
    for ref_label, raw_plist_path, required in plist_refs:
        if "$" in raw_plist_path:
            continue
        abs_plist = os.path.normpath(os.path.join(root_dir, raw_plist_path))
        if not os.path.isfile(abs_plist):
            if required:
                issues.append(
                    f"project.yml ({ref_label}): referenced plist '{raw_plist_path}' is missing and cannot be verified for ADR-0013."
                )
            continue
        real_plist = os.path.realpath(abs_plist)
        if real_plist in seen_plists:
            continue
        seen_plists.add(real_plist)
        rel_plist = os.path.relpath(abs_plist, root_dir)
        try:
            with open(abs_plist, "rb") as fh:
                plist_data = plistlib.load(fh)
        except Exception as exc:
            issues.append(
                f"{rel_plist}: failed to parse plist referenced by project.yml ({ref_label}) for ADR-0013: {exc}"
            )
            continue
        scan_plist_obj(plist_data, rel_plist)


SWIFTPM_DIRECTIVE_PREDICATES = {
    "os",
    "arch",
    "swift",
    "compiler",
    "canImport",
    "targetEnvironment",
    "hasFeature",
    "hasAttribute",
    "endian",
}
SWIFTPM_DIRECTIVE_OPS = {"&&", "||", ">=", "<=", ">", "<", "==", "!="}
SWIFTPM_TARGET_CTORS = {
    "target",
    "executableTarget",
    "testTarget",
    "macro",
    "plugin",
    "systemLibrary",
    "binaryTarget",
}
SWIFTPM_PRODUCT_CTORS = {"library", "executable", "plugin"}
SWIFTPM_STATIC_QUALIFIERS = {
    "Package",
    "Product",
    "Target",
    "Platform",
    "SupportedPlatform",
    "SwiftSetting",
    "LinkerSetting",
    "CSetting",
    "CXXSetting",
    "Resource",
    "BuildSettingCondition",
    "PluginCapability",
    "PackageDescription",
}
SWIFTPM_SETTING_VALUE_CTORS = {
    "linkedLibrary",
    "linkedFramework",
    "unsafeFlags",
    "define",
    "headerSearchPath",
    "enableUpcomingFeature",
    "enableExperimentalFeature",
    "copy",
    "process",
}


def walk_swift_files_safe(root_entry: str) -> list[str]:
    """Walk Swift source files under `root_entry`, following symlinks with inode cycle protection."""
    if os.path.isfile(root_entry):
        return [root_entry] if root_entry.endswith(".swift") else []
    if not os.path.isdir(root_entry):
        return []
    found: list[str] = []
    seen_dirs: set[tuple[int, int]] = set()
    for walk_root, dirnames, files in os.walk(root_entry, followlinks=True):
        try:
            st = os.stat(walk_root)
        except OSError:
            dirnames[:] = []
            continue
        dir_key = (st.st_dev, st.st_ino)
        if dir_key in seen_dirs:
            dirnames[:] = []
            continue
        seen_dirs.add(dir_key)
        dirnames.sort()
        for fname in sorted(files):
            if fname.endswith(".swift"):
                found.append(os.path.join(walk_root, fname))
    return found


def inspect_package_swift(
    root_dir: str,
    use_swiftpm: bool = True,
    visited_pkgs: set[str] | None = None,
) -> tuple[list[str], list[tuple[str, str]]]:
    """Inspect Package.swift (and any local path package dependencies recursively) via
    `swift package dump-package` and `swift package describe --type json`, with a strict
    static-manifest fallback when `swift` CLI is absent.
    Returns (errors, list of (target_name, abs_source_path))."""
    package_swift_path = os.path.join(root_dir, "Package.swift")
    if not os.path.isfile(package_swift_path):
        return [], []

    if visited_pkgs is None:
        visited_pkgs = set()
    real_pkg_root = os.path.realpath(root_dir)
    if real_pkg_root in visited_pkgs:
        return [], []
    visited_pkgs.add(real_pkg_root)

    issues: list[str] = []
    target_paths: list[tuple[str, str]] = []
    local_dep_dirs: list[str] = []

    # Reject version-specific SwiftPM manifests (`Package@swift-*.swift`) in ALL modes:
    # a clean version override can mask a retired reference in the base `Package.swift`
    # (or vice versa) because a single Swift toolchain only evaluates one manifest variant.
    for fname in sorted(os.listdir(root_dir)):
        if re.fullmatch(r"Package@swift-[^/]+\.swift", fname):
            issues.append(
                f"{fname}: version-specific SwiftPM manifests cannot be fully verified by a single toolchain (ADR-0013)."
            )

    # Always run lexical token/literal checks and reject environment-dependent branches
    # (`Context.environment` / `ProcessInfo`) in ALL modes so inactive manifest branches
    # cannot hide retired Mac Bridge declarations when an env var is unset.
    with open(package_swift_path, "r", encoding="utf-8") as fh:
        pkg_content = fh.read()
    pkg_strings: list[tuple[str, int]] = []
    pkg_interps: list[int] = []
    pkg_tokens = tokenize_swift(
        pkg_content,
        string_literals=pkg_strings,
        interpolation_lines=pkg_interps,
        emit_str_tokens=True,
    )
    tok_count = len(pkg_tokens)
    for imported_mod, imp_line in extract_imports(pkg_tokens):
        if imported_mod != "PackageDescription":
            issues.append(
                f"Package.swift:{imp_line}: import '{imported_mod}' is disallowed in Package.swift "
                "(only PackageDescription is allowed so manifests remain declarative for ADR-0013)."
            )
    for idx, (kind, text, lineno) in enumerate(pkg_tokens):
        if kind in {"ident", "backtick_ident"} and "macbridge" in text.lower():
            issues.append(
                f"Package.swift:{lineno}: retired Mac Bridge symbol '{text}' cannot be declared in Package.swift (ADR-0013)."
            )
        if kind in {"ident", "backtick_ident"} and text in {
            "Context",
            "ProcessInfo",
            "FileManager",
            "getenv",
            "CommandLine",
        }:
            issues.append(
                f"Package.swift:{lineno}: environment/runtime-dependent `{text}` in Package.swift cannot be fully verified across environments (ADR-0013)."
            )
        if kind == "ident" and text in {
            "switch",
            "guard",
            "for",
            "while",
            "repeat",
            "func",
            "class",
            "struct",
            "enum",
            "actor",
            "do",
            "try",
            "throw",
            "catch",
            "defer",
        }:
            issues.append(
                f"Package.swift:{lineno}: runtime control flow `{text}` in Package.swift cannot be statically verified across branches (ADR-0013)."
            )
        if kind == "punct" and text == "{":
            issues.append(
                f"Package.swift:{lineno}: executable block/closure `{{` in Package.swift cannot be statically verified (ADR-0013)."
            )
        if kind == "ident" and text == "if":
            prev_is_hash = idx > 0 and pkg_tokens[idx - 1][:2] == ("punct", "#")
            if not prev_is_hash:
                issues.append(
                    f"Package.swift:{lineno}: runtime `if` branch in Package.swift cannot be statically verified across branches (ADR-0013)."
                )
        if kind == "punct" and text == "?":
            issues.append(
                f"Package.swift:{lineno}: runtime ternary `?` branch in Package.swift cannot be statically verified across branches (ADR-0013)."
            )
    for literal, lineno in pkg_strings:
        if "macbridge" in literal.lower():
            issues.append(
                f"Package.swift:{lineno}: retired Mac Bridge string '{literal}' cannot be declared in Package.swift (ADR-0013)."
            )

    # Reject manifests with lexical/control-flow/import violations BEFORE invoking SwiftPM
    # so untrusted manifests (e.g. `while true {}`) can never hang or execute arbitrary code.
    if issues:
        return issues, target_paths

    has_conditional_compilation = any(
        pkg_tokens[idx][:2] == ("punct", "#")
        and idx + 1 < tok_count
        and pkg_tokens[idx + 1][:2] == ("ident", "if")
        for idx in range(tok_count)
    )

    if use_swiftpm and shutil.which("swift"):
        def walk_pkg(obj: object, label: str, seen_msgs: set[str]) -> None:
            if isinstance(obj, dict):
                for k, v in obj.items():
                    walk_pkg(v, f"{label}.{k}" if label else str(k), seen_msgs)
            elif isinstance(obj, list):
                for idx, item in enumerate(obj):
                    walk_pkg(item, f"{label}[{idx}]", seen_msgs)
            elif isinstance(obj, str) and "macbridge" in obj.lower():
                msg = f"Package.swift ({label}): retired Mac Bridge value '{obj}' cannot be declared (ADR-0013)."
                if msg not in seen_msgs:
                    seen_msgs.add(msg)
                    issues.append(msg)

        seen_pkg_msgs: set[str] = set()

        # 1. `dump-package` exposes full target settings (linkerSettings, swiftSettings, resources, local deps).
        try:
            dump_proc = subprocess.run(
                ["swift", "package", "dump-package"],
                cwd=root_dir,
                capture_output=True,
                text=True,
                check=False,
                timeout=30,
            )
        except subprocess.TimeoutExpired:
            issues.append("Package.swift: `swift package dump-package` timed out after 30s.")
            return issues, target_paths
        if dump_proc.returncode != 0:
            issues.append(
                f"Package.swift: `swift package dump-package` failed: "
                f"{dump_proc.stderr.strip() or dump_proc.stdout.strip()}"
            )
            return issues, target_paths
        try:
            dumped = json.loads(dump_proc.stdout)
        except json.JSONDecodeError as exc:
            issues.append(f"Package.swift: failed to parse `swift package dump-package` JSON: {exc}")
            return issues, target_paths
        if isinstance(dumped, dict):
            walk_pkg(dumped, "dump", seen_pkg_msgs)
            for dep in dumped.get("dependencies") or []:
                if not isinstance(dep, dict):
                    continue
                for fs_entry in dep.get("fileSystem") or []:
                    if isinstance(fs_entry, dict) and isinstance(fs_entry.get("path"), str) and fs_entry["path"]:
                        local_dep_dirs.append(
                            os.path.normpath(os.path.join(root_dir, fs_entry["path"]))
                        )

        # 2. `describe --type json` exposes authoritative resolved target paths and source file membership.
        try:
            desc_proc = subprocess.run(
                ["swift", "package", "describe", "--type", "json"],
                cwd=root_dir,
                capture_output=True,
                text=True,
                check=False,
                timeout=30,
            )
        except subprocess.TimeoutExpired:
            issues.append("Package.swift: `swift package describe --type json` timed out after 30s.")
            return issues, target_paths
        if desc_proc.returncode != 0:
            issues.append(
                f"Package.swift: `swift package describe --type json` failed: "
                f"{desc_proc.stderr.strip() or desc_proc.stdout.strip()}"
            )
            return issues, target_paths
        try:
            manifest = json.loads(desc_proc.stdout)
        except json.JSONDecodeError as exc:
            issues.append(
                f"Package.swift: failed to parse `swift package describe --type json` JSON: {exc}"
            )
            return issues, target_paths

        if isinstance(manifest, dict):
            for key in ("name", "manifest_display_name", "products", "targets", "dependencies"):
                walk_pkg(manifest.get(key), key, seen_pkg_msgs)
            for target in manifest.get("targets") or []:
                if not isinstance(target, dict):
                    continue
                tname = str(target.get("name") or "")
                raw_path = target.get("path")
                base_dir = (
                    os.path.normpath(os.path.join(root_dir, raw_path))
                    if isinstance(raw_path, str) and raw_path
                    else root_dir
                )
                raw_sources = target.get("sources")
                if isinstance(raw_sources, list):
                    for rel_src in raw_sources:
                        if isinstance(rel_src, str) and rel_src:
                            abs_src = os.path.normpath(os.path.join(base_dir, rel_src))
                            if not os.path.exists(abs_src):
                                issues.append(
                                    f"Package.swift: target '{tname}' resolved source '{rel_src}' does not exist at '{abs_src}'."
                                )
                            else:
                                target_paths.append((tname, abs_src))

        if not has_conditional_compilation:
            for dep_dir in local_dep_dirs:
                if not os.path.isfile(os.path.join(dep_dir, "Package.swift")):
                    issues.append(
                        f"Package.swift: local dependency path '{dep_dir}' is missing Package.swift."
                    )
                    continue
                sub_issues, sub_targets = inspect_package_swift(
                    dep_dir, use_swiftpm=use_swiftpm, visited_pkgs=visited_pkgs
                )
                issues.extend(sub_issues)
                target_paths.extend(sub_targets)
            return issues, target_paths

    # Strict static-manifest verification (always runs when swift CLI is unavailable OR when
    # Package.swift contains `#if` conditional compilation whose inactive branches SwiftPM skips):
    if pkg_interps:
        issues.append(
            f"Package.swift:{pkg_interps[0]}: string interpolation in Package.swift requires `swift` CLI to verify ADR-0013."
        )

    directive_lines: set[int] = set()
    for idx in range(tok_count - 1):
        if pkg_tokens[idx][:2] == ("punct", "#") and pkg_tokens[idx + 1][0] == "ident" and pkg_tokens[idx + 1][1] in {"if", "elseif"}:
            directive_lines.add(pkg_tokens[idx][2])

    for idx, (kind, text, lineno) in enumerate(pkg_tokens):
        in_directive = lineno in directive_lines
        if kind == "ident" and text in {"func", "struct", "class", "enum", "extension", "var"}:
            issues.append(
                f"Package.swift:{lineno}: mutable/custom declaration `{text}` in Package.swift requires `swift` CLI to verify ADR-0013."
            )
        # Allow only `=`, `] + <ident>`, and compile-time `#if`/`#elseif` predicate operators (`&&`, `||`, `>=`, etc.).
        if kind == "op" and text != "=":
            is_array_ident_concat = (
                text == "+"
                and idx > 0
                and idx + 1 < tok_count
                and pkg_tokens[idx - 1][0] == "punct"
                and pkg_tokens[idx - 1][1] == "]"
                and pkg_tokens[idx + 1][0] in {"ident", "backtick_ident"}
            )
            if not is_array_ident_concat and not (in_directive and text in SWIFTPM_DIRECTIVE_OPS):
                issues.append(
                    f"Package.swift:{lineno}: dynamic `{text}` expression in Package.swift requires `swift` CLI to verify ADR-0013."
                )
        # Reject method calls on string/array/grouped expressions (`["a","b"].joined()`, `"a".appending(...)`)
        # and on arbitrary identifiers (`parts.joined()`), allowing only known PackageDescription qualifiers.
        if kind == "punct" and text == "." and idx > 0:
            prev_k, prev_t, _ = pkg_tokens[idx - 1]
            if prev_k == "str" or (prev_k == "punct" and prev_t in {"]", ")"}):
                issues.append(
                    f"Package.swift:{lineno}: chained method/property access on expression in Package.swift requires `swift` CLI to verify ADR-0013."
                )
            elif (
                prev_k in {"ident", "backtick_ident"}
                and prev_t not in SWIFTPM_STATIC_QUALIFIERS
                and idx + 2 < tok_count
                and pkg_tokens[idx + 1][0] in {"ident", "backtick_ident"}
                and pkg_tokens[idx + 2][0] == "punct"
                and pkg_tokens[idx + 2][1] == "("
            ):
                issues.append(
                    f"Package.swift:{lineno}: computed method call `{prev_t}.{pkg_tokens[idx + 1][1]}(...)` in Package.swift requires `swift` CLI to verify ADR-0013."
                )
        # Reject free function calls except `Package(...)`, known PackageDescription types,
        # and compile-time predicates (`os(...)`, `arch(...)`, etc.) on `#if`/`#elseif` lines.
        if (
            kind in {"ident", "backtick_ident"}
            and idx + 1 < tok_count
            and pkg_tokens[idx + 1][0] == "punct"
            and pkg_tokens[idx + 1][1] == "("
        ):
            is_dot_member = idx > 0 and pkg_tokens[idx - 1][0] == "punct" and pkg_tokens[idx - 1][1] == "."
            is_directive_kw = (
                idx > 0
                and pkg_tokens[idx - 1][:2] == ("punct", "#")
                and text in {"if", "elseif"}
            )
            is_allowed_directive_pred = in_directive and text in SWIFTPM_DIRECTIVE_PREDICATES
            if (
                not is_dot_member
                and not is_directive_kw
                and text not in SWIFTPM_STATIC_QUALIFIERS
                and not is_allowed_directive_pred
            ):
                issues.append(
                    f"Package.swift:{lineno}: dynamic function call `{text}(...)` in Package.swift requires `swift` CLI to verify ADR-0013."
                )

    # Parse static call arguments for Package(...), products, targets, and setting constructors.
    def parse_call_args(
        open_paren_idx: int,
    ) -> tuple[dict[str, list[tuple[str, str, int]]], list[list[tuple[str, str, int]]], int]:
        depth = 0
        cur_label: str | None = None
        cur_tokens: list[tuple[str, str, int]] = []
        args_map: dict[str, list[tuple[str, str, int]]] = {}
        pos_args: list[list[tuple[str, str, int]]] = []
        j = open_paren_idx + 1
        while j < tok_count:
            tk, tt, tl = pkg_tokens[j]
            if tk == "punct" and tt in {"(", "[", "{"}:
                depth += 1
                cur_tokens.append((tk, tt, tl))
            elif tk == "punct" and tt in {")", "]", "}"}:
                if depth == 0 and tt == ")":
                    if cur_label is not None:
                        args_map[cur_label] = cur_tokens
                    elif cur_tokens:
                        pos_args.append(cur_tokens)
                    return args_map, pos_args, j
                depth -= 1
                cur_tokens.append((tk, tt, tl))
            elif depth == 0 and tk == "punct" and tt == ",":
                if cur_label is not None:
                    args_map[cur_label] = cur_tokens
                elif cur_tokens:
                    pos_args.append(cur_tokens)
                cur_label = None
                cur_tokens = []
            elif (
                depth == 0
                and cur_label is None
                and not cur_tokens
                and tk in {"ident", "backtick_ident"}
                and j + 1 < tok_count
                and pkg_tokens[j + 1][0] == "punct"
                and pkg_tokens[j + 1][1] == ":"
            ):
                cur_label = tt
                j += 1
            else:
                cur_tokens.append((tk, tt, tl))
            j += 1
        return args_map, pos_args, tok_count - 1

    def is_static_str_or_str_array(arg_toks: list[tuple[str, str, int]]) -> bool:
        if len(arg_toks) == 1 and arg_toks[0][0] == "str":
            return True
        if len(arg_toks) >= 2 and arg_toks[0][:2] == ("punct", "[") and arg_toks[-1][:2] == ("punct", "]"):
            for k_i, t_i, _ in arg_toks[1:-1]:
                if k_i == "str" or (k_i == "punct" and t_i == ","):
                    continue
                return False
            return True
        return False

    for idx, (kind, text, lineno) in enumerate(pkg_tokens):
        if kind not in {"ident", "backtick_ident"} or idx + 1 >= tok_count:
            continue
        if pkg_tokens[idx + 1][0] != "punct" or pkg_tokens[idx + 1][1] != "(":
            continue
        is_dot_ctor = idx > 0 and pkg_tokens[idx - 1][0] == "punct" and pkg_tokens[idx - 1][1] == "."
        if is_dot_ctor and text in SWIFTPM_SETTING_VALUE_CTORS:
            args_map, pos_args, _ = parse_call_args(idx + 1)
            if pos_args and not is_static_str_or_str_array(pos_args[0]):
                issues.append(
                    f"Package.swift:{lineno}: non-literal argument in `.{text}(...)` requires `swift` CLI to verify ADR-0013."
                )
            for arg_label, arg_toks in args_map.items():
                if arg_label in {"condition", "when"}:
                    continue
                if not is_static_str_or_str_array(arg_toks):
                    issues.append(
                        f"Package.swift:{lineno}: non-literal `{arg_label}:` argument in `.{text}(...)` requires `swift` CLI to verify ADR-0013."
                    )
            continue
        if is_dot_ctor and text == "package":
            args_map, _, _ = parse_call_args(idx + 1)
            if "path" in args_map:
                path_toks = args_map["path"]
                if len(path_toks) != 1 or path_toks[0][0] != "str":
                    issues.append(
                        f"Package.swift:{lineno}: non-literal `path:` in `.package(...)` requires `swift` CLI to verify ADR-0013."
                    )
                else:
                    local_dep_dirs.append(os.path.normpath(os.path.join(root_dir, path_toks[0][1])))
            continue
        is_target_ctor = is_dot_ctor and text in SWIFTPM_TARGET_CTORS
        is_product_ctor = is_dot_ctor and text in SWIFTPM_PRODUCT_CTORS
        is_package_ctor = text == "Package"
        if not (is_target_ctor or is_product_ctor or is_package_ctor):
            continue
        args_map, _, _ = parse_call_args(idx + 1)
        if "name" in args_map:
            name_toks = args_map["name"]
            if len(name_toks) != 1 or name_toks[0][0] != "str":
                issues.append(
                    f"Package.swift:{lineno}: non-literal `name:` in `{text}(...)` requires `swift` CLI to verify ADR-0013."
                )
        elif is_target_ctor or is_product_ctor:
            issues.append(
                f"Package.swift:{lineno}: `{text}(...)` without static `name:` requires `swift` CLI to verify ADR-0013."
            )

        if not is_target_ctor:
            continue
        if "exclude" in args_map or "sources" in args_map:
            issues.append(
                f"Package.swift:{lineno}: `exclude:`/`sources:` in `.{text}(...)` requires `swift` CLI to resolve target membership."
            )
            continue
        tname = (
            args_map["name"][0][1]
            if ("name" in args_map and len(args_map["name"]) == 1 and args_map["name"][0][0] == "str")
            else ""
        )
        if "path" in args_map:
            path_toks = args_map["path"]
            if len(path_toks) != 1 or path_toks[0][0] != "str":
                issues.append(
                    f"Package.swift:{lineno}: non-literal `path:` in `.{text}(...)` requires `swift` CLI to verify ADR-0013."
                )
                continue
            resolved_dir = os.path.normpath(os.path.join(root_dir, path_toks[0][1]))
            if os.path.exists(resolved_dir):
                target_paths.append((tname, resolved_dir))
        elif tname:
            if text == "plugin":
                default_bases: tuple[str, ...] = ("Plugins",)
            elif text == "testTarget":
                default_bases = ("Tests", "Sources", "Source", "src", "srcs")
            else:
                default_bases = ("Sources", "Source", "src", "srcs")
            # Match SwiftPM's predefined root selection order: check each base in priority order
            # (both `<base>/<tname>` and flat `<base>`) so a higher-priority root like `Sources/`
            # is never bypassed by a lower-priority directory like `Source/<tname>`.
            existing_bases = [
                os.path.join(root_dir, base)
                for base in default_bases
                if os.path.isdir(os.path.join(root_dir, base))
            ]
            found_root: str | None = None
            for base_dir in existing_bases:
                named_cand = os.path.join(base_dir, tname)
                if os.path.exists(named_cand):
                    found_root = os.path.normpath(named_cand)
                    break
                if walk_swift_files_safe(base_dir):
                    found_root = os.path.normpath(base_dir)
                    break
            if found_root is not None:
                target_paths.append((tname, found_root))
            else:
                issues.append(
                    f"Package.swift:{lineno}: target '{tname}' source root could not be determined without `swift` CLI."
                )

    for dep_dir in local_dep_dirs:
        if not os.path.isfile(os.path.join(dep_dir, "Package.swift")):
            issues.append(
                f"Package.swift: local dependency path '{dep_dir}' is missing Package.swift."
            )
            continue
        sub_issues, sub_targets = inspect_package_swift(
            dep_dir, use_swiftpm=use_swiftpm, visited_pkgs=visited_pkgs
        )
        issues.extend(sub_issues)
        target_paths.extend(sub_targets)

    return issues, target_paths


def extract_imports(tokens: list[tuple[str, str, int]]) -> list[tuple[str, int]]:
    """Return list of (module_name, lineno) for Swift import declarations."""
    imports: list[tuple[str, int]] = []
    count = len(tokens)
    for idx, (kind, text, lineno) in enumerate(tokens):
        if kind != "ident" or text != "import":
            continue
        if idx > 0:
            prev_kind, prev_text, _ = tokens[idx - 1]
            if prev_kind == "punct" and prev_text in {".", ":", "(", ","}:
                continue
            if prev_kind == "ident" and prev_text in NON_IMPORT_PREV_KEYWORDS:
                # Ignore `case` only when it is a real keyword, not member access like `ReviewOption.case`.
                is_member_kw = idx >= 2 and tokens[idx - 2][0] == "punct" and tokens[idx - 2][1] == "."
                if not is_member_kw:
                    continue
        if idx + 1 >= count:
            continue
        nxt_kind, nxt_text, _ = tokens[idx + 1]
        if nxt_kind == "punct" and nxt_text in {":", "(", "=", ".", ",", ")", "}", "]"}:
            continue
        target_idx = idx + 1
        if (
            nxt_kind == "ident"
            and nxt_text in IMPORT_SUBKIND_KEYWORDS
            and idx + 2 < count
            and tokens[idx + 2][0] in {"ident", "backtick_ident"}
        ):
            target_idx = idx + 2
        mod_kind, mod_name, mod_line = tokens[target_idx]
        if mod_kind in {"ident", "backtick_ident"}:
            imports.append((mod_name, mod_line))
    return imports


ACTOR_DECL_MODIFIERS = {
    "public",
    "private",
    "fileprivate",
    "internal",
    "package",
    "open",
    "distributed",
    "nonisolated",
}
ACTOR_CONTINUATION_KEYWORDS = {
    "as",
    "is",
    "await",
    "try",
    "throw",
    "yield",
    "where",
    "if",
    "while",
    "guard",
    "switch",
    "for",
    "case",
    "let",
    "var",
}


def is_switch_case_colon(tokens: list[tuple[str, str, int]], colon_idx: int) -> bool:
    """True when `tokens[colon_idx]` is the `:` closing a `default:` or `case ...:` switch label."""
    if colon_idx >= 1 and tokens[colon_idx - 1][0] == "ident" and tokens[colon_idx - 1][1] == "default":
        return True
    depth = 0
    ternary_colons = 0
    for k in range(colon_idx - 1, -1, -1):
        tk, tt, tline = tokens[k]
        if tk == "punct":
            if tt in {")", "]", "}"}:
                depth += 1
                continue
            if tt in {"(", "[", "{"}:
                if depth == 0:
                    return False
                depth -= 1
                continue
            if depth == 0:
                if tt == ":":
                    ternary_colons += 1
                elif tt == "?":
                    is_as_try_q = (
                        k >= 1
                        and tokens[k - 1][0] == "ident"
                        and tokens[k - 1][1] in {"as", "try"}
                        and tokens[k - 1][2] == tline
                        and not (k >= 2 and tokens[k - 2][0] == "punct" and tokens[k - 2][1] == ".")
                    )
                    if is_as_try_q:
                        continue
                    if ternary_colons > 0:
                        ternary_colons -= 1
                    else:
                        return False
                elif tt == ";":
                    return False
        elif depth == 0:
            if tk == "ident" and tt == "case":
                return True
            if tk == "op" and tt == "=":
                return False
    return False


def check_mac_bridge_tokens(
    rel_file: str, module_name: str, tokens: list[tuple[str, str, int]]
) -> list[str]:
    """Check tokenized Swift file for retired MacBridge references (ADR-0012 / ADR-0013)."""
    issues: list[str] = []
    for kind, text, lineno in tokens:
        if kind in {"ident", "backtick_ident"} and "macbridge" in text.lower():
            issues.append(
                f"{rel_file}:{lineno}: {module_name} cannot reference retired MacBridge symbol '{text}' "
                "(ADR-0012 and ADR-0013 require BYOK-only AI runtime)."
            )
    return issues


def check_ios_adr0012_tokens(rel_file: str, tokens: list[tuple[str, str, int]]) -> list[str]:
    """Check tokenized Swift file for retired pre-ADR-0012 views and non-BYOK MacBridge references."""
    issues: list[str] = []
    count = len(tokens)
    for idx, (kind, text, lineno) in enumerate(tokens):
        if kind == "ident" and text in TYPE_DECL_KEYWORDS and idx + 1 < count:
            if idx > 0:
                prev_kind, prev_text, prev_line = tokens[idx - 1]
                if prev_kind == "punct" and prev_text in {".", ",", "(", "["}:
                    continue
                if prev_kind == "ident" and prev_text == "import":
                    continue
                if text == "actor":
                    prev_is_member = idx >= 2 and tokens[idx - 2][0] == "punct" and tokens[idx - 2][1] == "."
                    if prev_kind == "punct" and prev_text == ":":
                        if not is_switch_case_colon(tokens, idx - 1):
                            continue
                    elif prev_line == lineno:
                        is_attr_ident = idx >= 2 and tokens[idx - 2][0] == "punct" and tokens[idx - 2][1] == "@"
                        is_valid_actor_prev = (
                            (prev_kind == "punct" and prev_text in {";", "{", "}", ")"})
                            or (
                                prev_kind == "ident"
                                and not prev_is_member
                                and (prev_text in ACTOR_DECL_MODIFIERS or prev_text == "in")
                            )
                            or is_attr_ident
                        )
                        if not is_valid_actor_prev:
                            continue
                    elif prev_kind == "op":
                        # Postfix operators (`1+++`) emit `postfix_op` and complete a statement,
                        # whereas infix operators (`_ =\nactor`) continue an expression.
                        is_op_decl = idx >= 2 and tokens[idx - 2][0] == "ident" and tokens[idx - 2][1] == "operator"
                        if not is_op_decl:
                            continue
                    elif prev_kind == "punct" and prev_text in {"?", "!"}:
                        # Non-postfix `?` / `!` (`as?`, `as!`, `try?`, `try!`, ternary `?`, prefix `!`)
                        # require a following operand/type on the next line.
                        continue
                    elif prev_kind == "ident" and not prev_is_member and prev_text in ACTOR_CONTINUATION_KEYWORDS:
                        continue
            nxt_kind, nxt_text, nxt_line = tokens[idx + 1]
            if nxt_kind in {"ident", "backtick_ident"} and nxt_text in RETIRED_IOS_VIEW_NAMES:
                is_valid_decl = False
                if idx + 2 < count:
                    after_kind, after_text, _ = tokens[idx + 2]
                    if text == "typealias":
                        is_valid_decl = after_kind in {"op", "postfix_op"} and after_text in {"=", "<"}
                    else:
                        is_valid_decl = (
                            (after_kind == "punct" and after_text in {"{", ":"})
                            or (after_kind in {"op", "postfix_op"} and after_text == "<")
                            or (after_kind == "ident" and after_text == "where")
                        )
                if is_valid_decl:
                    issues.append(
                        f"{rel_file}:{nxt_line}: retired pre-ADR-0012 view type '{nxt_text}' "
                        "cannot be reintroduced in BioCoachIOS (use FitNotes/BYOK surfaces and sync specs/feature-map.json)."
                    )
    issues.extend(check_mac_bridge_tokens(rel_file, "BioCoachIOS", tokens))
    return issues


def check_repository(
    root_dir: str,
    check_git_tracked: bool = True,
    use_xcodegen: bool = True,
    use_swiftpm: bool = True,
) -> tuple[list[str], int]:
    manifest_path = os.path.join(root_dir, "monorepo.json")
    errors: list[str] = []

    def fail(msg: str) -> None:
        errors.append(msg)

    # 1. Never track generated .xcodeproj bundles in git.
    if check_git_tracked:
        tracked = subprocess.check_output(["git", "ls-files"], cwd=root_dir, text=True).splitlines()
        for f in tracked:
            if re.search(r"\.xcodeproj(/|$)", f):
                fail(
                    f"Tracked .xcodeproj file found in git: {f}. Edit project.yml and run ./scripts/gen-xcode.sh."
                )

    # 2. Load monorepo.json manifest and verify every directory under Packages/ and Apps/ is declared.
    if not os.path.isfile(manifest_path):
        fail("Missing monorepo.json manifest at repository root.")
        return errors, 0

    with open(manifest_path, "r", encoding="utf-8") as fh:
        manifest = json.load(fh)

    layer_rank = {layer["name"]: layer["rank"] for layer in manifest.get("layers", [])}
    modules: dict[str, dict] = manifest.get("modules", {})

    declared_paths = {m["path"] for m in modules.values()}
    for name, cfg in modules.items():
        if "macbridge" in name.lower() or "macbridge" in cfg.get("path", "").lower():
            fail(
                f"Retired Mac Bridge module '{name}' ({cfg.get('path', '')}) cannot be declared in monorepo.json (ADR-0013)."
            )

    for container in ("Packages", "Apps"):
        abs_root = os.path.join(root_dir, container)
        if not os.path.isdir(abs_root):
            continue
        for entry in sorted(os.listdir(abs_root)):
            rel = f"{container}/{entry}"
            if not os.path.isdir(os.path.join(root_dir, rel)):
                continue
            if "macbridge" in entry.lower():
                fail(
                    f"Retired Mac Bridge directory '{rel}' cannot be reintroduced (ADR-0013)."
                )
            if rel not in declared_paths:
                fail(f"Undeclared monorepo module directory '{rel}'. Register it in monorepo.json.")

    # 3. Verify layer rank monotonicity and ZERO circular dependencies (DFS 3-color cycle detector).
    graph: dict[str, list[str]] = {}
    for name, cfg in modules.items():
        deps = cfg.get("allowedInternalDeps", [])
        graph[name] = deps
        my_rank = layer_rank.get(cfg.get("layer", ""), -1)
        if my_rank < 0:
            fail(f"Module '{name}' references unknown layer '{cfg.get('layer')}'.")
        for dep in deps:
            if dep not in modules:
                fail(f"Module '{name}' declares unknown internal dependency '{dep}'.")
                continue
            dep_rank = layer_rank.get(modules[dep].get("layer", ""), -1)
            if dep_rank >= my_rank and not (
                cfg.get("layer") == "engine" and modules[dep].get("layer") == "domain"
            ):
                if dep_rank > my_rank:
                    fail(
                        f"Layer violation: '{name}' (layer {cfg['layer']}, rank {my_rank}) "
                        f"cannot depend on higher-rank '{dep}' (layer {modules[dep]['layer']}, rank {dep_rank})."
                    )
                elif dep_rank == my_rank:
                    fail(
                        f"Same-layer coupling violation: '{name}' cannot depend on sibling '{dep}' "
                        f"in layer '{cfg['layer']}'. Extract shared types to a lower layer."
                    )

    WHITE, GRAY, BLACK = 0, 1, 2
    color = {node: WHITE for node in graph}
    stack: list[str] = []

    def dfs(node: str) -> None:
        color[node] = GRAY
        stack.append(node)
        for nxt in graph.get(node, []):
            if nxt not in color:
                continue
            if color[nxt] == GRAY:
                cycle_start = stack.index(nxt)
                cycle = " -> ".join(stack[cycle_start:] + [nxt])
                fail(f"Circular module dependency detected in monorepo.json: {cycle}")
            elif color[nxt] == WHITE:
                dfs(nxt)
        stack.pop()
        color[node] = BLACK

    for node in sorted(graph):
        if color[node] == WHITE:
            dfs(node)

    project_yml_path = os.path.join(root_dir, "project.yml")
    raw_xcodegen_errors: list[str] = []
    inspect_raw_xcodegen_env_vars(project_yml_path, raw_xcodegen_errors)
    errors.extend(raw_xcodegen_errors)

    # Discover additional Xcode target source roots and explicit Swift files from project.yml
    # ONLY after raw YAML validation passes so invalid specs never invoke XcodeGen.
    parsed_xcodegen_spec: dict | None = None
    resolved_via_xcodegen = False
    target_sources: dict[str, list[str]] = {}
    if not raw_xcodegen_errors:
        try:
            target_sources, parsed_xcodegen_spec, resolved_via_xcodegen = parse_project_target_sources(
                project_yml_path, use_xcodegen=use_xcodegen
            )
        except RuntimeError as exc:
            fail(str(exc))
            target_sources = {}

        if isinstance(parsed_xcodegen_spec, dict):
            scan_nested_macbridge_values(parsed_xcodegen_spec, "", errors)
            inspect_xcodegen_build_settings(parsed_xcodegen_spec, root_dir, errors)

    visited_pkgs: set[str] = set()
    pkg_errors, pkg_target_paths = inspect_package_swift(
        root_dir, use_swiftpm=use_swiftpm, visited_pkgs=visited_pkgs
    )
    errors.extend(pkg_errors)

    if isinstance(parsed_xcodegen_spec, dict) and isinstance(parsed_xcodegen_spec.get("packages"), dict):
        for pname, pcfg in parsed_xcodegen_spec["packages"].items():
            if isinstance(pcfg, dict) and isinstance(pcfg.get("path"), str) and pcfg["path"]:
                local_pkg_dir = os.path.normpath(os.path.join(root_dir, pcfg["path"]))
                if os.path.isfile(os.path.join(local_pkg_dir, "Package.swift")):
                    sub_errs, sub_targets = inspect_package_swift(
                        local_pkg_dir, use_swiftpm=use_swiftpm, visited_pkgs=visited_pkgs
                    )
                    errors.extend(sub_errs)
                    pkg_target_paths.extend(sub_targets)

    def resolve_target_swift_files(
        targets_to_resolve: list[str], primary_src_fallback: str | None = None
    ) -> list[str]:
        root_paths: list[str] = []
        declared_any_target_sources = False
        has_missing_required = False
        for tgt in targets_to_resolve:
            if tgt in target_sources:
                declared_any_target_sources = True
            for rel_src, is_optional in target_sources.get(tgt, []):
                abs_src = os.path.normpath(os.path.join(root_dir, rel_src))
                if not os.path.exists(abs_src):
                    if is_optional:
                        continue
                    has_missing_required = True
                    fail(
                        f"project.yml target '{tgt}' declares missing source path '{rel_src}'."
                    )
                    continue
                if abs_src not in root_paths:
                    root_paths.append(abs_src)

        if (
            declared_any_target_sources
            and not has_missing_required
            and resolved_via_xcodegen
            and parsed_xcodegen_spec is not None
        ):
            try:
                return resolve_compiled_swift_via_xcodegen(
                    project_yml_path, targets_to_resolve, parsed_spec=parsed_xcodegen_spec
                )
            except RuntimeError as exc:
                fail(str(exc))
                return []

        if primary_src_fallback is not None and (
            not declared_any_target_sources or primary_src_fallback not in root_paths
        ):
            root_paths.insert(0, primary_src_fallback)

        swift_files: list[str] = []
        seen_files: set[str] = set()
        for src_entry in root_paths:
            for fpath in walk_swift_files_safe(src_entry):
                norm_f = os.path.normpath(fpath)
                if norm_f not in seen_files:
                    seen_files.add(norm_f)
                    swift_files.append(norm_f)
        return swift_files

    def module_swift_files(mod_name: str, cfg: dict) -> list[str]:
        extra_targets = [mod_name]
        if mod_name == "BioCoachIOS":
            extra_targets.append("BioCoachRestWidget")
        primary_src = os.path.normpath(os.path.join(root_dir, cfg["path"], "Sources"))
        return resolve_target_swift_files(extra_targets, primary_src_fallback=primary_src)

    # 4. Scan actual Swift imports across every module's Swift inputs and enforce purity + ADR-0012/ADR-0013 guards.
    actual_edges: dict[str, set[str]] = {name: set() for name in modules}
    scanned_files: set[str] = set()
    covered_xcode_targets: set[str] = set()
    for name, cfg in modules.items():
        covered_xcode_targets.add(name)
        if name == "BioCoachIOS":
            covered_xcode_targets.add("BioCoachRestWidget")
        primary_src = os.path.join(root_dir, cfg["path"], "Sources")
        allowed = set(cfg.get("allowedInternalDeps", [])) | set(cfg.get("allowedExternalImports", []))
        if not os.path.isdir(primary_src):
            fail(f"Module '{name}' is missing Sources/ directory at {cfg['path']}/Sources.")
            continue

        for fpath in module_swift_files(name, cfg):
            scanned_files.add(os.path.normpath(os.path.abspath(fpath)))
            fname = os.path.basename(fpath)
            rel_file = os.path.relpath(fpath, root_dir)

            if name == "BioCoachIOS" and fname in RETIRED_IOS_VIEW_FILES:
                fail(
                    f"{rel_file}: retired pre-ADR-0012 view '{fname}' cannot be reintroduced in BioCoachIOS "
                    "(use FitNotes/BYOK surfaces and keep specs/feature-map.json in sync)."
                )

            with open(fpath, "r", encoding="utf-8") as fh:
                content = fh.read()
            tokens = tokenize_swift(content)

            for imported, lineno in extract_imports(tokens):
                if imported in modules:
                    actual_edges[name].add(imported)
                    if imported == name:
                        fail(f"{rel_file}:{lineno}: module '{name}' cannot self-import.")
                if imported not in allowed:
                    fail(
                        f"{rel_file}:{lineno}: '{name}' cannot import '{imported}' "
                        f"(allowed: {', '.join(sorted(allowed))})"
                    )

            if name == "BioCoachIOS":
                errors.extend(check_ios_adr0012_tokens(rel_file, tokens))
            else:
                errors.extend(check_mac_bridge_tokens(rel_file, name, tokens))

            if cfg.get("deterministicSourcesOnly"):
                if re.search(r"\b(Date\(\)|UUID\(\))", content):
                    fail(
                        f"{rel_file}: '{name}' must stay deterministic "
                        "(pass explicit dates/IDs instead of calling Date() or UUID())."
                    )

        tests_dir = os.path.join(root_dir, cfg["path"], "Tests")
        test_files = []
        if os.path.isdir(tests_dir):
            for walk_root, dirnames, fs in os.walk(tests_dir):
                dirnames.sort()
                for fname in sorted(fs):
                    if not fname.endswith(".swift"):
                        continue
                    if fname.endswith("Tests.swift"):
                        test_files.append(fname)
                    fpath = os.path.join(walk_root, fname)
                    scanned_files.add(os.path.normpath(os.path.abspath(fpath)))
                    rel_test = os.path.relpath(fpath, root_dir)
                    with open(fpath, "r", encoding="utf-8") as fh:
                        test_tokens = tokenize_swift(fh.read())
                    errors.extend(check_mac_bridge_tokens(rel_test, name, test_tokens))
        if cfg.get("requiresUnitTests") and not test_files:
            fail(f"Module '{name}' is missing unit tests under {cfg['path']}/Tests/*Tests.swift.")

    # 4b. Scan compiled Swift files from additional XcodeGen targets and SwiftPM targets
    # outside monorepo.json so retired Mac Bridge symbols cannot hide in extra targets.
    for extra_tname in sorted(target_sources):
        if extra_tname in covered_xcode_targets:
            continue
        for fpath in resolve_target_swift_files([extra_tname]):
            norm_path = os.path.normpath(os.path.abspath(fpath))
            if norm_path in scanned_files:
                continue
            scanned_files.add(norm_path)
            rel_file = os.path.relpath(fpath, root_dir)
            with open(fpath, "r", encoding="utf-8") as fh:
                extra_tokens = tokenize_swift(fh.read())
            errors.extend(check_mac_bridge_tokens(rel_file, extra_tname, extra_tokens))

    for pkg_tname, pkg_src_entry in pkg_target_paths:
        for fpath in walk_swift_files_safe(pkg_src_entry):
            norm_path = os.path.normpath(os.path.abspath(fpath))
            if norm_path in scanned_files:
                continue
            scanned_files.add(norm_path)
            rel_file = os.path.relpath(fpath, root_dir)
            with open(fpath, "r", encoding="utf-8") as fh:
                pkg_src_tokens = tokenize_swift(fh.read())
            errors.extend(check_mac_bridge_tokens(rel_file, pkg_tname or "Package.swift", pkg_src_tokens))

    # 5. Also run DFS cycle detection on actual observed Swift imports (belt-and-suspenders).
    obs_color = {node: WHITE for node in actual_edges}
    obs_stack: list[str] = []

    def obs_dfs(node: str) -> None:
        obs_color[node] = GRAY
        obs_stack.append(node)
        for nxt in sorted(actual_edges.get(node, set())):
            if obs_color[nxt] == GRAY:
                idx = obs_stack.index(nxt)
                fail("Circular Swift import graph detected: " + " -> ".join(obs_stack[idx:] + [nxt]))
            elif obs_color[nxt] == WHITE:
                obs_dfs(nxt)
        obs_stack.pop()
        obs_color[node] = BLACK

    for node in sorted(actual_edges):
        if obs_color[node] == WHITE:
            obs_dfs(node)

    return errors, len(modules)


def run_self_tests() -> None:
    # 1. Lexer & token checks for comments, multiline/raw strings, interpolation, backticks, and imports.
    clean_strings = '''
import SwiftUI
// MacBridgeCoach TrainingView
/* nested /* MacBridgeTransport struct TrainingView {} */ comment */
let plain = "MacBridgeCoach struct TrainingView {}"
let raw = #"quote " /* MacBridgeTransport struct DailyCoachView {}"#
let multi = """
" /*
MacBridgeService
struct CalendarPlanView {}
"""
let rawMulti = #"""
""" /*
MacBridgePairing
struct BYOKView {}
"""#
let extRegex = #/MacBridgeCoach struct TrainingView {}/#
let escapedExtRegex = #/abc\/#MacBridgeCoach/#
let bareRegex = /MacBridgeTransport/
let ternaryRegex = Bool.random() ? /MacBridgeCoach/ : /normal/
var yieldRegex: Regex<Substring> { _read { yield /MacBridgeCoach/ } }
let escapedTrailingSpaceRegex = /MacBridgeCoach\ /
let prefixBangRegex = !/MacBridgeCoach/.contains(captureNamed: "ok")
let memberImportComment = a ./* comment */import
let afterMember = FoundationModels.self
let memberImportLineComment = a .// comment
import
let combiningAccentMember = sample.e\u0301import
let afterCombining = 1
let emojiMember = sample.🐶import
let afterEmoji = 1
let dollarProjected = $import
let afterDollar = 1
let midFeff = import\ufeffFoundation
enum Selector { static let `struct` = 0 }
func TrainingView(_ body: () -> Void = {}) { body() }
func cleanCalls(actor: Int) {
    _ = Selector.struct
    TrainingView()
    _ = actor
    TrainingView {}
    _ =
        actor
    TrainingView {}
    _ = Bool.random() ? 1 :
        actor
    TrainingView {}
}
func cleanMultilineCast(_ value: Any) {
    typealias actor = Int
    _ = value as?
        actor
    TrainingView {}
    _ = value as!
        actor
    TrainingView {}
}
let divisionRatio = 100 / 2 + 50 / 5
'''
    toks_clean = tokenize_swift(clean_strings)
    assert extract_imports(toks_clean) == [("SwiftUI", 2)], f"unexpected imports: {extract_imports(toks_clean)}"
    assert check_ios_adr0012_tokens("Clean.swift", toks_clean) == [], (
        f"false positive on strings/comments/regexes: {check_ios_adr0012_tokens('Clean.swift', toks_clean)}"
    )

    # 2. Retired view declarations across comments, newlines, backticks, raw/multiline strings, and regexes.
    retired_cases = [
        ("inline_comment", "struct/**/TrainingView {}"),
        ("newline", "struct\nTrainingView {}"),
        ("backtick", "struct `TrainingView` {}"),
        ("after_raw_string", 'let s = #"quote " /*"#\nstruct DailyCoachView {}'),
        ("after_multiline_string", 'let m = """\n" /*\n"""\nclass CalendarPlanView {}'),
        ("after_extended_regex_quote", 'let pattern = #/["]/#\nstruct TrainingView {}'),
        ("after_escaped_ext_regex_quote", 'let pattern = #/abc\\/#["]/#\nstruct TrainingView {}'),
        ("after_bare_regex_quote", 'let pattern = /["]/\nstruct DailyCoachView {}'),
        ("after_escaped_trailing_space_regex", 'let pattern = /["]\\ /\nstruct TrainingView {}'),
        ("after_prefix_bang_regex", 'let result = !/["]/.contains(captureNamed: "quote")\nstruct TrainingView {}'),
        ("after_ternary_bare_regex_quote", 'let pattern = Bool.random() ? /["]/ : /normal/\nstruct TrainingView {}'),
        ("after_yield_bare_regex_quote", 'var pattern: Regex<Substring> { _read { yield /["]/ } }\nstruct TrainingView {}'),
        ("actor_decl", "actor TrainingView {}"),
        ("mainactor_actor_decl", "@MainActor actor TrainingView {}"),
        ("public_actor_decl", "public actor TrainingView {}"),
        ("after_op_decl_actor", "postfix operator .⊕.\nactor TrainingView {}"),
        ("after_postfix_expr_actor", "postfix operator +++\nlet x = 1+++\nactor TrainingView {}"),
        ("switch_default_actor", "func check(_ v: Int) {\n    switch v {\n    default:\n        actor TrainingView {}\n    }\n}"),
        ("switch_case_actor", "func check(_ v: Int) {\n    switch v {\n    case 1:\n        actor TrainingView {}\n    default: break\n    }\n}"),
        ("switch_optional_pattern_actor", "func check(_ v: Int?) {\n    switch v {\n    case let present?:\n        actor TrainingView {}\n        _ = present\n    case nil:\n        break\n    }\n}"),
        ("switch_optional_copy_pattern_actor", "func check(_ v: Int?) {\n    switch v {\n    case let copy?:\n        actor TrainingView {}\n        _ = copy\n    case nil:\n        break\n    }\n}"),
        ("switch_where_as_qmark_actor", "func check(_ v: Any) {\n    switch v {\n    case _ where v as? Int == 1:\n        actor TrainingView {}\n    default:\n        break\n    }\n}"),
        ("closure_in_multiline_actor", "func test() {\n    run { _ in\n        actor TrainingView {}\n    }\n}"),
        ("closure_in_sameline_actor", "func test() { run { _ in actor TrainingView {} } }"),
        ("after_member_case_actor", "enum E { static let `case` = 1 }\nfunc test() {\n    _ = E.case\n    actor TrainingView {}\n}"),
        ("after_copy_ident_actor", "func test() {\n    let copy = 1\n    _ = copy\n    actor TrainingView {}\n}"),
        ("after_copy_bang_actor", "func test(_ copy: Int?) {\n    _ = copy!\n    actor TrainingView {}\n}"),
        ("switch_default_struct", "func check(_ v: Int) {\n    switch v {\n    default:\n        struct TrainingView {}\n    }\n}"),
        ("multiline_generic_struct", "struct TrainingView<\n    Element\n> {}"),
        ("multiline_generic_actor", "actor TrainingView<\n    Element\n> {}"),
        ("multiline_generic_typealias", "typealias BYOKView<\n    Element\n> = [Element]"),
        ("typealias", "typealias `BYOKView` = Int"),
    ]
    for label, src in retired_cases:
        issues = check_ios_adr0012_tokens(f"{label}.swift", tokenize_swift(src))
        assert len(issues) == 1 and "retired pre-ADR-0012 view type" in issues[0], (
            f"failed to catch retired view case '{label}': {issues}"
        )

    # 3. Non-BYOK MacBridge symbols in code and string interpolation (including MacBridgeTransport).
    macbridge_cases = [
        ("transport", "let t: MacBridgeTransport? = nil"),
        ("backtick_symbol", "let x = `MacBridgeCoach`.self"),
        ("interpolation", 'let msg = "\\(MacBridgeTransport.self)"'),
        ("raw_interpolation", 'let msg = #"prefix \\#(MacBridgeService.self) suffix"#'),
        ("multiline_interpolation", 'let msg = """\n\\(MacBridgePairing.self)\n"""'),
    ]
    for label, src in macbridge_cases:
        issues = check_ios_adr0012_tokens(f"{label}.swift", tokenize_swift(src))
        assert len(issues) == 1 and "MacBridge" in issues[0], (
            f"failed to catch MacBridge case '{label}': {issues}"
        )

    # 4. Comment-prefixed, newline, backticked, regex-preceded, partial-range-preceded, and submodule imports.
    import_cases = [
        ("block_comment", "/* comment */ import FoundationModels"),
        ("newline", "import\nFoundationModels"),
        ("vtab_whitespace", "import\x0bFoundationModels"),
        ("ff_whitespace", "import\x0cFoundationModels"),
        ("nul_whitespace", "import\x00FoundationModels"),
        ("nbsp_whitespace", "import\xa0FoundationModels"),
        ("utf8_bom", "\ufeffimport FoundationModels"),
        ("cr_line_comment", "// comment\rimport FoundationModels"),
        ("backtick", "import `FoundationModels`"),
        ("subkind", "import struct FoundationModels.LanguageModelSession"),
        ("after_extended_regex_quote", 'let pattern = #/["]/#\nimport FoundationModels'),
        ("after_escaped_ext_regex_quote", 'let pattern = #/abc\\/#["]/#\nimport FoundationModels'),
        ("after_bare_regex_quote", 'let pattern = /["]/\nimport FoundationModels'),
        ("after_bare_regex_trailing_nbsp", 'let pattern = /"\xa0/\nimport FoundationModels'),
        ("after_bare_regex_leading_nbsp", 'let pattern = /\xa0"/\nimport FoundationModels'),
        ("after_bare_regex_comment_bracket", 'let pattern = /(?# [)"/\nimport FoundationModels'),
        ("after_bare_regex_qe_bracket", 'let pattern = /\\Q[\\E"/\nimport FoundationModels'),
        ("after_bare_regex_x_comment_bracket", 'let pattern = /(?x: # [ )"/\nimport FoundationModels'),
        ("after_try_qmark_bare_regex", 'let value = try?/"/.firstMatch(in: String())\nimport FoundationModels'),
        ("after_try_bang_bare_regex", 'let value = try!/"/.firstMatch(in: String())\nimport FoundationModels'),
        ("after_prefix_tilde_bare_regex", 'let pattern = ~/"/\nimport FoundationModels'),
        ("after_comment_prefix_tilde_bare_regex", 'let pattern = /* comment */~/"/\nimport FoundationModels'),
        ("after_prefix_dot_op_bare_regex", 'let pattern = .~./"/\nimport FoundationModels'),
        ("after_ternary_bare_regex_quote", 'let pattern = Bool.random() ? /["]/ : /normal/\nimport FoundationModels'),
        ("after_partial_range", "let offsets = 1...\nimport FoundationModels"),
        ("after_dot_ended_operator", "postfix operator .+.\nimport FoundationModels"),
        ("after_unicode_dot_operator", "postfix operator .⊕.\nimport FoundationModels"),
        ("after_combining_unicode_dot_operator", "postfix operator .⊕\u0301.\nimport FoundationModels"),
        ("after_question_dot_operator", "postfix operator .?.\nimport FoundationModels"),
        ("after_bang_dot_operator", "postfix operator .!.\nimport FoundationModels"),
        (
            "after_keyword_member_access",
            "enum ReviewOption { static let `let` = 0; static let `case` = 1 }\n"
            "let selected = ReviewOption.let\n"
            "import FoundationModels",
        ),
        (
            "after_case_member_access",
            "enum ReviewOption { static let `case` = 1 }\n"
            "let selected = ReviewOption.case\n"
            "import FoundationModels",
        ),
    ]
    for label, src in import_cases:
        found = [m for m, _ in extract_imports(tokenize_swift(src))]
        assert "FoundationModels" in found, f"failed to extract import in '{label}': {found}"

    # 5. End-to-end temporary repo check covering YAML flow sequences, quoted target keys, inline comments, and explicit files.
    with tempfile.TemporaryDirectory() as td:
        os.makedirs(os.path.join(td, "Apps", "BioCoachIOS", "Sources"))
        os.makedirs(os.path.join(td, "Apps", "BioCoachIOS", "RestTimerShared"))
        with open(os.path.join(td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump(
                {
                    "layers": [{"rank": 4, "name": "apps"}],
                    "modules": {
                        "BioCoachIOS": {
                            "path": "Apps/BioCoachIOS",
                            "layer": "apps",
                            "allowedInternalDeps": [],
                            "allowedExternalImports": ["Foundation", "SwiftUI"],
                            "requiresUnitTests": False,
                        }
                    },
                },
                fh,
            )
        # 5a: Block list with quoted target key, inline YAML comments, and explicit Swift file.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                '  "BioCoachIOS":\n'
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                "      - path: Apps/BioCoachIOS/RestTimerShared # shared directory\n"
                "      - path: Apps/BioCoachIOS/Single.swift # explicit Swift file\n"
            )
        with open(os.path.join(td, "Apps", "BioCoachIOS", "Sources", "App.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "import SwiftUI\n"
                "struct CleanApp {\n"
                '    var pattern: Regex<Substring> { _read { yield /["]/ } }\n'
                "}\n"
                "struct TrainingView {}\n"
            )
        with open(
            os.path.join(td, "Apps", "BioCoachIOS", "RestTimerShared", "BadShared.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write(
                "/* sneaky */ import FoundationModels\n"
                "struct/**/TrainingView {}\n"
                "let transport: MacBridgeTransport? = nil\n"
            )
        with open(
            os.path.join(td, "Apps", "BioCoachIOS", "Single.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write(
                'let pattern = #/abc\\/#["]/#\n'
                "import FoundationModels\n"
                "struct DailyCoachView {}\n"
            )
        errs, _ = check_repository(td, check_git_tracked=False)
        joined = "\n".join(errs)
        assert any("App.swift" in e and "TrainingView" in e for e in errs), (
            f"missing yield-regex App.swift TrainingView error: {errs}"
        )
        assert "BadShared.swift" in joined and "FoundationModels" in joined, (
            f"missing RestTimerShared FoundationModels error: {errs}"
        )
        assert "BadShared.swift" in joined and "TrainingView" in joined, (
            f"missing RestTimerShared TrainingView error: {errs}"
        )
        assert "BadShared.swift" in joined and "MacBridgeTransport" in joined, (
            f"missing RestTimerShared MacBridgeTransport error: {errs}"
        )
        assert any("Single.swift" in e and "DailyCoachView" in e for e in errs), (
            f"missing explicit Single.swift error: {errs}"
        )
        assert any("Single.swift" in e and "FoundationModels" in e for e in errs), (
            f"missing explicit Single.swift FoundationModels error: {errs}"
        )

        # 5b: YAML flow sequence `sources: [ ... ]` with explicit file.
        with open(os.path.join(td, "Apps", "BioCoachIOS", "Sources", "App.swift"), "w", encoding="utf-8") as fh:
            fh.write("import SwiftUI\nstruct CleanApp {}\n")
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources: [Apps/BioCoachIOS/Sources, Apps/BioCoachIOS/Single.swift]\n"
            )
        errs_flow, _ = check_repository(td, check_git_tracked=False)
        assert any("Single.swift" in e and "DailyCoachView" in e for e in errs_flow), (
            f"missing flow-sequence Single.swift DailyCoachView error: {errs_flow}"
        )
        assert any("Single.swift" in e and "FoundationModels" in e for e in errs_flow), (
            f"missing flow-sequence Single.swift FoundationModels error: {errs_flow}"
        )

        # 5c: Missing optional: true passes; missing required, optional: false, and quoted optional: "false" fail
        # in BOTH xcodegen and YAML-fallback modes.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                "      - path: MissingOptional.swift\n"
                "        optional: true\n"
            )
        for mode_label, use_xg in (("xcodegen", True), ("yaml-fallback", False)):
            errs_opt, _ = check_repository(td, check_git_tracked=False, use_xcodegen=use_xg)
            assert errs_opt == [], f"{mode_label} should accept missing optional: true source: {errs_opt}"

        for opt_case, opt_yaml in (
            ("missing_required", ""),
            ("optional_bool_false", "        optional: false\n"),
            ("optional_quoted_false", '        optional: "false"\n'),
        ):
            with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
                fh.write(
                    "name: BioCoachTest\n"
                    "targets:\n"
                    "  BioCoachIOS:\n"
                    "    type: application\n"
                    "    platform: iOS\n"
                    "    sources:\n"
                    "      - path: Apps/BioCoachIOS/Sources\n"
                    "      - path: MissingRequired.swift\n"
                    f"{opt_yaml}"
                )
            for mode_label, use_xg in (("xcodegen", True), ("yaml-fallback", False)):
                errs_req, _ = check_repository(td, check_git_tracked=False, use_xcodegen=use_xg)
                assert any("MissingRequired.swift" in e for e in errs_req), (
                    f"{mode_label} ({opt_case}) should reject missing required source: {errs_req}"
                )

        # 5d: XcodeGen composition features (`include`, 3-level mixed relativePaths, `sources:REPLACE`,
        # `targetTemplates`): resolved natively when xcodegen CLI is available, and fail closed when absent.
        os.makedirs(os.path.join(td, "A", "B"))
        os.makedirs(os.path.join(td, "A", "C"))
        os.makedirs(os.path.join(td, "C"))
        with open(os.path.join(td, "C", "leaf.yml"), "w", encoding="utf-8") as fh:
            fh.write("targets:\n  BioCoachIOS:\n    sources:\n      - path: Apps/BioCoachIOS/Sources\n")
        with open(os.path.join(td, "A", "B", "Actual.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                'let pattern = /["]\\ /\n'
                'let result = !/["]/.contains(captureNamed: "quote")\n'
                "import FoundationModels\n"
                "struct DailyCoachView {}\n"
            )
        with open(os.path.join(td, "A", "C", "leaf.yml"), "w", encoding="utf-8") as fh:
            fh.write("targets:\n  BioCoachIOS:\n    sources:\n      - path: Actual.swift\n")
        with open(os.path.join(td, "A", "B", "mid.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - path: C/leaf.yml\n    relativePaths: false\n")
        with open(os.path.join(td, "A", "outer.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - path: B/mid.yml\n    relativePaths: true\n")
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "include:\n"
                "  - path: A/outer.yml\n"
                "    relativePaths: true\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
            )
        if shutil.which("xcodegen"):
            errs_3lvl, _ = check_repository(td, check_git_tracked=False, use_xcodegen=True)
            assert any("A/B/Actual.swift" in e and "DailyCoachView" in e for e in errs_3lvl), (
                f"xcodegen missed 3-level include A/B/Actual.swift DailyCoachView: {errs_3lvl}"
            )
            assert any("A/B/Actual.swift" in e and "FoundationModels" in e for e in errs_3lvl), (
                f"xcodegen missed 3-level include A/B/Actual.swift FoundationModels: {errs_3lvl}"
            )
        errs_inc_fb, _ = check_repository(td, check_git_tracked=False, use_xcodegen=False)
        assert any("include" in e and "requires xcodegen CLI" in e for e in errs_inc_fb), (
            f"YAML fallback must fail closed on include: {errs_inc_fb}"
        )

        # `sources:REPLACE` modifier (over an included base target): resolved natively by xcodegen,
        # fails closed in YAML fallback (both on `include` and standalone `:REPLACE`).
        with open(os.path.join(td, "Guarded.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct TrainingView {}\n")
        with open(os.path.join(td, "base-ios.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
            )
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "include:\n"
                "  - base-ios.yml\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    sources:REPLACE:\n"
                "      - path: Guarded.swift\n"
            )
        if shutil.which("xcodegen"):
            errs_rep, _ = check_repository(td, check_git_tracked=False, use_xcodegen=True)
            assert any("Guarded.swift" in e and "TrainingView" in e for e in errs_rep), (
                f"xcodegen missed sources:REPLACE TrainingView: {errs_rep}"
            )
            assert any("Guarded.swift" in e and "FoundationModels" in e for e in errs_rep), (
                f"xcodegen missed sources:REPLACE FoundationModels: {errs_rep}"
            )
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:REPLACE:\n"
                "      - path: Guarded.swift\n"
            )
        errs_rep_fb, _ = check_repository(td, check_git_tracked=False, use_xcodegen=False)
        assert any(":REPLACE" in e and "requires xcodegen CLI" in e for e in errs_rep_fb), (
            f"YAML fallback must fail closed on sources:REPLACE: {errs_rep_fb}"
        )

        # `targetTemplates`: fails closed in YAML fallback.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targetTemplates:\n"
                "  BaseIOS:\n"
                "    sources: [Apps/BioCoachIOS/Single.swift]\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    templates: [BaseIOS]\n"
            )
        errs_tpl_fb, _ = check_repository(td, check_git_tracked=False, use_xcodegen=False)
        assert any("targetTemplates" in e and "requires xcodegen CLI" in e for e in errs_tpl_fb), (
            f"YAML fallback must fail closed on targetTemplates: {errs_tpl_fb}"
        )

        # 5e: `$` variable substitution in optional source path must fail closed in raw validation
        # BEFORE invoking XcodeGen in BOTH xcodegen and YAML-fallback modes (ADR-0013).
        with open(os.path.join(td, "Extra.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct DailyCoachView {}\n")
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                '      - path: "${ARCH_REVIEW_SRC}"\n'
                "        optional: true\n"
            )
        prev_env = os.environ.get("ARCH_REVIEW_SRC")
        os.environ["ARCH_REVIEW_SRC"] = "Extra.swift"
        try:
            for mode_xg in (False, True):
                if mode_xg and not shutil.which("xcodegen"):
                    continue
                errs_env_mode, _ = check_repository(td, check_git_tracked=False, use_xcodegen=mode_xg)
                assert any("ARCH_REVIEW_SRC" in e and "ADR-0013" in e for e in errs_env_mode), (
                    f"raw validation must fail closed on ${{ARCH_REVIEW_SRC}} (xcodegen={mode_xg}): {errs_env_mode}"
                )
        finally:
            if prev_env is None:
                os.environ.pop("ARCH_REVIEW_SRC", None)
            else:
                os.environ["ARCH_REVIEW_SRC"] = prev_env

        # 5f: Source `excludes` / `includes` filters (including glob edge cases and scalar filters):
        # - With xcodegen CLI: authoritative PBXSourcesBuildPhase matches Xcode compile membership 100%
        # - Without xcodegen CLI (YAML fallback): fails closed on any non-empty includes/excludes (list or scalar)
        os.makedirs(os.path.join(td, "Extras", "Nested"))
        os.makedirs(os.path.join(td, "Extras", "aNest"))
        with open(os.path.join(td, "Extras", "Included.swift"), "w", encoding="utf-8") as fh:
            fh.write("import SwiftUI\nstruct CleanExtra {}\n")
        with open(os.path.join(td, "Extras", "Excluded.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct TrainingView {}\n")
        with open(os.path.join(td, "Extras", "Top.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct TopBad {}\n")
        with open(os.path.join(td, "Extras", "Nested", "NestedBad.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct NestedClean {}\n")
        with open(os.path.join(td, "Extras", "aNest", "Example.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct ANestBad {}\n")
        with open(os.path.join(td, "Extras", ".Hidden.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct HiddenClean {}\n")
        with open(os.path.join(td, "Extras", "EnvIncluded.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct EnvClean {}\n")

        # Literal exclusion omits Excluded.swift with zero false positives under xcodegen, fails closed in YAML fallback.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                "      - path: Extras\n"
                "        includes:\n"
                "          - '{Included,Excluded}.swift'\n"
                "        excludes:\n"
                "          - Excluded.swift\n"
            )
        if shutil.which("xcodegen"):
            errs_exc, _ = check_repository(td, check_git_tracked=False, use_xcodegen=True)
            assert errs_exc == [], f"xcodegen falsely flagged excluded file: {errs_exc}"
        errs_exc_fb, _ = check_repository(td, check_git_tracked=False, use_xcodegen=False)
        assert any("source filters" in e and "require xcodegen CLI" in e for e in errs_exc_fb), (
            f"YAML fallback must fail closed on includes/excludes: {errs_exc_fb}"
        )

        # Tricky XcodeGen exclude patterns (`*.swift`, `[.]Hidden.swift`, `a**.swift`, `" Top.swift "`, `Top.swift/`):
        # all still compile their respective files in XcodeGen's Sources build phase and must be caught.
        if shutil.which("xcodegen"):
            for pat_yaml, expected_file in (
                ('"*.swift"', "NestedBad.swift"),
                ('"[.]Hidden.swift"', ".Hidden.swift"),
                ('"a**.swift"', "Example.swift"),
                ('" Top.swift "', "Top.swift"),
                ('"Top.swift/"', "Top.swift"),
            ):
                with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
                    fh.write(
                        "name: BioCoachTest\n"
                        "targets:\n"
                        "  BioCoachIOS:\n"
                        "    type: application\n"
                        "    platform: iOS\n"
                        "    sources:\n"
                        "      - path: Apps/BioCoachIOS/Sources\n"
                        "      - path: Extras\n"
                        "        excludes:\n"
                        f"          - {pat_yaml}\n"
                    )
                errs_pat, _ = check_repository(td, check_git_tracked=False, use_xcodegen=True)
                assert any(expected_file in e and "FoundationModels" in e for e in errs_pat), (
                    f"xcodegen missed {expected_file} under excludes: [{pat_yaml}]: {errs_pat}"
                )

        # Scalar `includes: Included.swift` and `excludes: Top.swift`: XcodeGen ignores scalar filters
        # (compiling all files in Extras), while YAML fallback fails closed explicitly.
        for scalar_line in ("        includes: Included.swift\n", "        excludes: Top.swift\n"):
            with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
                fh.write(
                    "name: BioCoachTest\n"
                    "targets:\n"
                    "  BioCoachIOS:\n"
                    "    type: application\n"
                    "    platform: iOS\n"
                    "    sources:\n"
                    "      - path: Apps/BioCoachIOS/Sources\n"
                    "      - path: Extras\n"
                    f"{scalar_line}"
                )
            if shutil.which("xcodegen"):
                errs_sc_xg, _ = check_repository(td, check_git_tracked=False, use_xcodegen=True)
                assert any("Top.swift" in e and "FoundationModels" in e for e in errs_sc_xg), (
                    f"xcodegen missed Top.swift under scalar {scalar_line.strip()}: {errs_sc_xg}"
                )
            errs_sc_fb, _ = check_repository(td, check_git_tracked=False, use_xcodegen=False)
            assert any("source filters" in e and "require xcodegen CLI" in e for e in errs_sc_fb), (
                f"YAML fallback must fail closed on scalar {scalar_line.strip()}: {errs_sc_fb}"
            )

        # Env var inside `includes` filter: rejected in raw validation in ALL modes before XcodeGen.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                "      - path: Extras\n"
                "        includes:\n"
                '          - "${ARCH_REVIEW_FILTER}"\n'
            )
        prev_filt = os.environ.get("ARCH_REVIEW_FILTER")
        os.environ["ARCH_REVIEW_FILTER"] = "EnvIncluded.swift"
        try:
            for mode_xg in (False, True):
                if mode_xg and not shutil.which("xcodegen"):
                    continue
                errs_fenv_mode, _ = check_repository(td, check_git_tracked=False, use_xcodegen=mode_xg)
                assert any("ARCH_REVIEW_FILTER" in e and "ADR-0013" in e for e in errs_fenv_mode), (
                    f"raw validation must fail closed on env var in includes filter (xcodegen={mode_xg}): {errs_fenv_mode}"
                )
        finally:
            if prev_filt is None:
                os.environ.pop("ARCH_REVIEW_FILTER", None)
            else:
                os.environ["ARCH_REVIEW_FILTER"] = prev_filt

        # 5g: Filtered sources with Info.plist / nested groups in a separate tree (zero checkout writes,
        # no FileNotFoundError), `type: syncedFolder` dot-prefixed membershipExceptions + explicitFolders,
        # and membership-affecting project `options` (`defaultSourceDirectoryType: folder`).
        with open(os.path.join(td, "Apps", "BioCoachIOS", "RestTimerShared", "BadShared.swift"), "w", encoding="utf-8") as fh:
            fh.write("import SwiftUI\nstruct CleanRestShared {}\n")
        os.makedirs(os.path.join(td, "Synced", "Bundled"))
        with open(os.path.join(td, "Synced", ".Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct ExcludedDotSynced {}\n")
        with open(os.path.join(td, "Synced", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct SiblingCleanSynced {}\n")
        with open(os.path.join(td, "Synced", "Bundled", "Bad.swift"), "w", encoding="utf-8") as fh:
            fh.write("import FoundationModels\nstruct BundledResourceOnly {}\n")
        missing_plist = os.path.join(td, "Apps", "BioCoachIOS", "ShouldNotBeCreatedInfo.plist")
        assert not os.path.exists(missing_plist)
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    info:\n"
                "      path: Apps/BioCoachIOS/ShouldNotBeCreatedInfo.plist\n"
                "      properties:\n"
                "        CFBundleDisplayName: Test\n"
                "    sources:\n"
                "      - path: Apps/BioCoachIOS/Sources\n"
                "        excludes:\n"
                "          - Nonexistent.swift\n"
                "      - path: Apps/BioCoachIOS/RestTimerShared\n"
                "      - path: Synced\n"
                "        type: syncedFolder\n"
                "        explicitFolders:\n"
                "          - Bundled\n"
                "        excludes:\n"
                "          - .Clean.swift\n"
            )
        if shutil.which("xcodegen"):
            errs_sync, _ = check_repository(td, check_git_tracked=False, use_xcodegen=True)
            assert not os.path.exists(missing_plist), "arch-check must never write Info.plist into checkout!"
            assert any("Synced/Clean.swift" in e and "FoundationModels" in e for e in errs_sync), (
                f"xcodegen missed sibling Synced/Clean.swift when .Clean.swift excluded: {errs_sync}"
            )
            assert not any("Synced/.Clean.swift" in e for e in errs_sync), (
                f"xcodegen falsely flagged excluded Synced/.Clean.swift: {errs_sync}"
            )
            assert not any("Synced/Bundled/Bad.swift" in e for e in errs_sync), (
                f"xcodegen falsely flagged explicitFolder Synced/Bundled/Bad.swift: {errs_sync}"
            )

            # Unfiltered `type: syncedFolder` + `explicitFolders: [Bundled]` (no includes/excludes).
            with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
                fh.write(
                    "name: BioCoachTest\n"
                    "targets:\n"
                    "  BioCoachIOS:\n"
                    "    type: application\n"
                    "    platform: iOS\n"
                    "    sources:\n"
                    "      - path: Synced\n"
                    "        type: syncedFolder\n"
                    "        explicitFolders:\n"
                    "          - Bundled\n"
                )
            errs_unfilt_sync, _ = check_repository(td, check_git_tracked=False, use_xcodegen=True)
            assert any("Synced/Clean.swift" in e and "FoundationModels" in e for e in errs_unfilt_sync), (
                f"unfiltered syncedFolder missed Synced/Clean.swift: {errs_unfilt_sync}"
            )
            assert not any("Synced/Bundled/Bad.swift" in e for e in errs_unfilt_sync), (
                f"unfiltered syncedFolder falsely flagged explicitFolder Synced/Bundled/Bad.swift: {errs_unfilt_sync}"
            )

        # Unfiltered `options.defaultSourceDirectoryType: folder` (no includes/excludes):
        # xcodegen places Extras in Resources (0 errors); YAML fallback fails closed.
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "options:\n"
                "  defaultSourceDirectoryType: folder\n"
                "targets:\n"
                "  BioCoachIOS:\n"
                "    type: application\n"
                "    platform: iOS\n"
                "    sources:\n"
                "      - path: Extras\n"
            )
        if shutil.which("xcodegen"):
            errs_folder_opt, _ = check_repository(td, check_git_tracked=False, use_xcodegen=True)
            assert errs_folder_opt == [], (
                f"unfiltered defaultSourceDirectoryType: folder should not scan resource folder as Sources: {errs_folder_opt}"
            )
        errs_folder_fb, _ = check_repository(td, check_git_tracked=False, use_xcodegen=False)
        assert any("defaultSourceDirectoryType" in e and "requires xcodegen CLI" in e for e in errs_folder_fb), (
            f"YAML fallback must fail closed on defaultSourceDirectoryType: folder: {errs_folder_fb}"
        )

    # 6. ADR-0013 repo-wide Mac Bridge retirement guards (monorepo.json, Apps/, project.yml schemes/settings/targets,
    # Package.swift resolved manifest + lexical fallback, and extra targets outside monorepo.json).
    with tempfile.TemporaryDirectory() as td:
        os.makedirs(os.path.join(td, "Packages", "BioCoachCoach", "Sources", "BioCoachCoach"))
        os.makedirs(os.path.join(td, "Packages", "BioCoachCoach", "Tests", "BioCoachCoachTests"))
        os.makedirs(os.path.join(td, "Packages", "Example", "Extra"))
        os.makedirs(os.path.join(td, "Apps", "BioCoachMacBridge", "Sources"))
        with open(os.path.join(td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump(
                {
                    "layers": [
                        {"rank": 1, "name": "engine"},
                        {"rank": 4, "name": "apps"},
                    ],
                    "modules": {
                        "BioCoachCoach": {
                            "path": "Packages/BioCoachCoach",
                            "layer": "engine",
                            "allowedInternalDeps": [],
                            "allowedExternalImports": ["Foundation"],
                            "requiresUnitTests": True,
                        },
                        "BioCoachMacBridge": {
                            "path": "Apps/BioCoachMacBridge",
                            "layer": "apps",
                            "allowedInternalDeps": [],
                            "allowedExternalImports": ["Foundation"],
                            "requiresUnitTests": False,
                        },
                    },
                },
                fh,
            )
        with open(os.path.join(td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: BioCoachTest\n"
                "schemes:\n"
                "  BioCoachMacBridge:\n"
                "    build:\n"
                "      targets:\n"
                "        NeutralCompanion: all\n"
                "targets:\n"
                "  NeutralCompanion:\n"
                "    type: application\n"
                "    platform: macOS\n"
                "    settings:\n"
                "      base:\n"
                "        PRODUCT_NAME: BioCoachMacBridge\n"
                "        PRODUCT_BUNDLE_IDENTIFIER: dev.biocoach.macbridge\n"
                "    sources:\n"
                "      - path: Packages/Example/Extra\n"
            )
        with open(
            os.path.join(td, "Packages", "BioCoachCoach", "Sources", "BioCoachCoach", "Coach.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write("import Foundation\nstruct Coach { let bridge: BioCoachMacBridge? = nil }\n")
        with open(
            os.path.join(td, "Packages", "BioCoachCoach", "Tests", "BioCoachCoachTests", "CoachTests.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write("import Foundation\nlet stub: MacBridgeService? = nil\n")
        with open(
            os.path.join(td, "Packages", "Example", "Extra", "App.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write("import Foundation\nstruct BioCoachMacBridge {}\n")
        with open(
            os.path.join(td, "Apps", "BioCoachMacBridge", "Sources", "App.swift"),
            "w",
            encoding="utf-8",
        ) as fh:
            fh.write("import Foundation\nstruct BridgeApp {}\n")

        for mode_xg in (False, True):
            if mode_xg and not shutil.which("xcodegen"):
                continue
            errs_mb, _ = check_repository(td, check_git_tracked=False, use_xcodegen=mode_xg)
            assert any("monorepo.json" in e and "BioCoachMacBridge" in e for e in errs_mb), (
                f"missing monorepo.json Mac Bridge error (xcodegen={mode_xg}): {errs_mb}"
            )
            assert any("Apps/BioCoachMacBridge" in e and "ADR-0013" in e for e in errs_mb), (
                f"missing Apps/BioCoachMacBridge directory error (xcodegen={mode_xg}): {errs_mb}"
            )
            assert any("schemes.BioCoachMacBridge" in e for e in errs_mb), (
                f"missing project.yml scheme Mac Bridge error (xcodegen={mode_xg}): {errs_mb}"
            )
            assert any("PRODUCT_NAME" in e and "BioCoachMacBridge" in e for e in errs_mb), (
                f"missing project.yml PRODUCT_NAME Mac Bridge error (xcodegen={mode_xg}): {errs_mb}"
            )
            assert any("PRODUCT_BUNDLE_IDENTIFIER" in e and "dev.biocoach.macbridge" in e for e in errs_mb), (
                f"missing project.yml PRODUCT_BUNDLE_IDENTIFIER Mac Bridge error (xcodegen={mode_xg}): {errs_mb}"
            )
            assert any("Coach.swift" in e and "BioCoachMacBridge" in e for e in errs_mb), (
                f"missing non-iOS Coach.swift MacBridge symbol error (xcodegen={mode_xg}): {errs_mb}"
            )
            assert any("CoachTests.swift" in e and "MacBridgeService" in e for e in errs_mb), (
                f"missing CoachTests.swift MacBridge symbol error (xcodegen={mode_xg}): {errs_mb}"
            )
            assert any("Packages/Example/Extra/App.swift" in e and "BioCoachMacBridge" in e for e in errs_mb), (
                f"missing extra XcodeGen target App.swift MacBridge error (xcodegen={mode_xg}): {errs_mb}"
            )

        # 6b: SwiftPM manifest resolved evaluation (interpolation, concatenation, multiline continuation,
        # and clean acceptance of unrelated `Mac\("OS")Bridge` -> `MacOSBridge`).
        pkg_td = os.path.join(td, "SwiftPMCases")
        os.makedirs(os.path.join(pkg_td, "Sources", "Neutral"))
        with open(os.path.join(pkg_td, "Sources", "Neutral", "Main.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Neutral {}\n")
        with open(os.path.join(pkg_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)

        def write_pkg(target_name_expr: str) -> None:
            with open(os.path.join(pkg_td, "Package.swift"), "w", encoding="utf-8") as fh:
                fh.write(
                    "// swift-tools-version: 6.0\n"
                    "// BioCoachMacBridge comment should be ignored\n"
                    "import PackageDescription\n"
                    "let package = Package(\n"
                    '    name: "CleanPkg",\n'
                    "    targets: [\n"
                    "        .executableTarget(\n"
                    f"            name: {target_name_expr},\n"
                    '            path: "Sources/Neutral"\n'
                    "        ),\n"
                    "    ]\n"
                    ")\n"
                )

        # Valid unrelated interpolated name `MacOSBridge` must pass when swift CLI is available,
        # and must not falsely trigger a MacBridge match in lexical fallback.
        write_pkg('"Mac\\("OS")Bridge"')
        if shutil.which("swift"):
            errs_valid_pm, _ = check_repository(pkg_td, check_git_tracked=False, use_swiftpm=True)
            assert errs_valid_pm == [], f"valid MacOSBridge target falsely rejected: {errs_valid_pm}"
        errs_valid_fb, _ = check_repository(pkg_td, check_git_tracked=False, use_swiftpm=False)
        assert not any("retired Mac Bridge string" in e for e in errs_valid_fb), (
            f"lexical fallback falsely joined segments around interpolation: {errs_valid_fb}"
        )

        # Retired names via interpolation, `+` concatenation, multiline continuation with trailing spaces,
        # and Unicode scalar escape must all be rejected.
        retired_pkg_exprs = [
            ("interpolation", '"BioCoachMac\\("Bridge")"'),
            ("concatenation", '"BioCoachMac" + "Bridge"'),
            ("multiline_continuation", '"""\n            BioCoachMac\\  \n            Bridge\n            """'),
            ("unicode_escape", '"BioCoach\\u{4D}acBridge"'),
        ]
        for label, expr in retired_pkg_exprs:
            write_pkg(expr)
            if shutil.which("swift"):
                errs_pm, _ = check_repository(pkg_td, check_git_tracked=False, use_swiftpm=True)
                assert any("Package.swift" in e and "Mac Bridge" in e for e in errs_pm), (
                    f"swiftpm check missed retired {label} manifest: {errs_pm}"
                )
            errs_fb, _ = check_repository(pkg_td, check_git_tracked=False, use_swiftpm=False)
            assert any("Package.swift" in e for e in errs_fb), (
                f"lexical fallback missed retired {label} manifest: {errs_fb}"
            )

        # Neutral SwiftPM target outside monorepo.json containing MacBridge symbol in source file.
        write_pkg('"NeutralTarget"')
        with open(os.path.join(pkg_td, "Sources", "Neutral", "Main.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        if shutil.which("swift"):
            errs_pm_src, _ = check_repository(pkg_td, check_git_tracked=False, use_swiftpm=True)
            assert any("Main.swift" in e and "MacBridgeTransport" in e for e in errs_pm_src), (
                f"swiftpm target source scan missed MacBridgeTransport: {errs_pm_src}"
            )

        # 6c: Referenced XcodeGen configFiles (.xcconfig + #include + $(VAR) expansion).
        cfg_td = os.path.join(td, "XCConfigCase")
        os.makedirs(os.path.join(cfg_td, "Sources"))
        with open(os.path.join(cfg_td, "Sources", "App.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct CleanNeutral {}\n")
        with open(os.path.join(cfg_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(cfg_td, "SharedIdentity.xcconfig"), "w", encoding="utf-8") as fh:
            fh.write(
                "// Retired app name via variable expansion\n"
                "BRAND_PREFIX = BioCoachMac\n"
                "BRAND_SUFFIX = Bridge\n"
                "PRODUCT_NAME = $(BRAND_PREFIX)$(BRAND_SUFFIX)\n"
            )
        with open(os.path.join(cfg_td, "Release.xcconfig"), "w", encoding="utf-8") as fh:
            fh.write(
                '#include "SharedIdentity.xcconfig"\n'
                "PRODUCT_BUNDLE_IDENTIFIER = dev.biocoach.macbridge\n"
            )
        with open(os.path.join(cfg_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: NeutralApp\n"
                "targets:\n"
                "  Neutral:\n"
                "    type: application\n"
                "    platform: macOS\n"
                "    configFiles:\n"
                "      Release: Release.xcconfig\n"
                "    sources:\n"
                "      - path: Sources\n"
            )
        for mode_xg in (False, True):
            if mode_xg and not shutil.which("xcodegen"):
                continue
            errs_cfg, _ = check_repository(cfg_td, check_git_tracked=False, use_xcodegen=mode_xg)
            assert any("configFiles" in e and "ADR-0013" in e for e in errs_cfg), (
                f"configFiles must fail closed for ADR-0013 (xcodegen={mode_xg}): {errs_cfg}"
            )

        # 6d: SwiftPM Source/ discovery, exclude: honoring, and no-Swift fallback coverage
        # for computed names (`("BioCoachMac") + ("Bridge")`, `["BioCoachMac", "Bridge"].joined()`)
        # and extra custom target path (`path: "FixtureSources"`).
        src_td = os.path.join(td, "SwiftPMSourceLayout")
        os.makedirs(os.path.join(src_td, "Source", "Neutral"))
        with open(os.path.join(src_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(src_td, "Source", "Neutral", "Neutral.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(src_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "LayoutPkg", targets: [.target(name: "Neutral")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_src_dir, _ = check_repository(src_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Source/Neutral/Neutral.swift" in e and "MacBridgeTransport" in e for e in errs_src_dir), (
                f"missed Source/Neutral/Neutral.swift MacBridgeTransport (swiftpm={mode_pm}): {errs_src_dir}"
            )

        # Excluded file via `exclude: ["Old.swift"]` must pass under SwiftPM and fail closed without Swift.
        excl_td = os.path.join(td, "SwiftPMExclude")
        os.makedirs(os.path.join(excl_td, "Sources", "Neutral"))
        with open(os.path.join(excl_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(excl_td, "Sources", "Neutral", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Clean {}\n")
        with open(os.path.join(excl_td, "Sources", "Neutral", "Old.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(excl_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "let package = Package(\n"
                '    name: "ExclPkg",\n'
                '    targets: [.target(name: "Neutral", exclude: ["Old.swift"])]\n'
                ")\n"
            )
        if shutil.which("swift"):
            errs_excl_pm, _ = check_repository(excl_td, check_git_tracked=False, use_swiftpm=True)
            assert errs_excl_pm == [], f"excluded Old.swift falsely flagged under SwiftPM: {errs_excl_pm}"
        errs_excl_fb, _ = check_repository(excl_td, check_git_tracked=False, use_swiftpm=False)
        assert any("exclude" in e and "swift" in e for e in errs_excl_fb), (
            f"no-Swift fallback must fail closed on exclude: {errs_excl_fb}"
        )

        # No-Swift fallback rejects computed target names and scans extra custom target `path: "FixtureSources"`.
        for label, expr in (
            ("paren_concat", '("BioCoachMac") + ("Bridge")'),
            ("array_joined", '["BioCoachMac", "Bridge"].joined()'),
        ):
            write_pkg(expr)
            if shutil.which("swift"):
                errs_comp_pm, _ = check_repository(pkg_td, check_git_tracked=False, use_swiftpm=True)
                assert any("Package.swift" in e and "Mac Bridge" in e for e in errs_comp_pm), (
                    f"swiftpm missed computed {label}: {errs_comp_pm}"
                )
            errs_comp_fb, _ = check_repository(pkg_td, check_git_tracked=False, use_swiftpm=False)
            assert any("Package.swift" in e and "swift" in e for e in errs_comp_fb), (
                f"no-Swift fallback missed computed {label}: {errs_comp_fb}"
            )

        fix_td = os.path.join(td, "SwiftPMFixtureSources")
        os.makedirs(os.path.join(fix_td, "FixtureSources"))
        with open(os.path.join(fix_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(fix_td, "FixtureSources", "Neutral.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(fix_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "FixPkg", targets: [.target(name: "Neutral", path: "FixtureSources")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_fix, _ = check_repository(fix_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("FixtureSources/Neutral.swift" in e and "MacBridgeTransport" in e for e in errs_fix), (
                f"missed FixtureSources/Neutral.swift MacBridgeTransport (swiftpm={mode_pm}): {errs_fix}"
            )

        # 6e: SwiftPM linkerSettings (dump-package), backticked `.target` + testTarget under Sources/
        # (no-Swift fallback), and Xcode precedence (target settings.base overrides target xcconfig).
        link_td = os.path.join(td, "SwiftPMLinkerSettings")
        os.makedirs(os.path.join(link_td, "Sources", "Neutral"))
        with open(os.path.join(link_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(link_td, "Sources", "Neutral", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Model {}\n")
        with open(os.path.join(link_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "let package = Package(\n"
                '    name: "LinkPkg",\n'
                '    targets: [.target(name: "Neutral", linkerSettings: [.linkedLibrary("MacBridge")])]\n'
                ")\n"
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_link, _ = check_repository(link_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Package.swift" in e and "MacBridge" in e for e in errs_link), (
                f"missed linkerSettings linkedLibrary MacBridge (swiftpm={mode_pm}): {errs_link}"
            )

        bt_td = os.path.join(td, "SwiftPMBacktickAndTestSources")
        os.makedirs(os.path.join(bt_td, "FixtureSources"))
        os.makedirs(os.path.join(bt_td, "Sources", "NeutralTests"))
        with open(os.path.join(bt_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(bt_td, "FixtureSources", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(bt_td, "Sources", "NeutralTests", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeService {}\n")
        with open(os.path.join(bt_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "let package = Package(\n"
                '    name: "BtPkg",\n'
                "    targets: [\n"
                '        .`target`(name: "Neutral", path: "FixtureSources"),\n'
                '        .testTarget(name: "NeutralTests", dependencies: ["Neutral"]),\n'
                "    ]\n"
                ")\n"
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_bt, _ = check_repository(bt_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("FixtureSources/Model.swift" in e and "MacBridgeTransport" in e for e in errs_bt), (
                f"missed backticked .`target` FixtureSources/Model.swift (swiftpm={mode_pm}): {errs_bt}"
            )
            assert any("Sources/NeutralTests/Model.swift" in e and "MacBridgeService" in e for e in errs_bt), (
                f"missed testTarget under Sources/NeutralTests/Model.swift (swiftpm={mode_pm}): {errs_bt}"
            )

        prec_td = os.path.join(td, "XCConfigPrecedence")
        os.makedirs(os.path.join(prec_td, "Sources"))
        with open(os.path.join(prec_td, "Sources", "App.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct CleanApp {}\n")
        with open(os.path.join(prec_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(prec_td, "Release.xcconfig"), "w", encoding="utf-8") as fh:
            fh.write("PREFIX = BioCoachOther\nPRODUCT_NAME = $(PREFIX)Bridge\n")
        with open(os.path.join(prec_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: PrecApp\n"
                "targets:\n"
                "  Neutral:\n"
                "    type: application\n"
                "    platform: macOS\n"
                "    configFiles:\n"
                "      Release: Release.xcconfig\n"
                "    settings:\n"
                "      base:\n"
                "        PREFIX: BioCoachMac\n"
                "    sources:\n"
                "      - path: Sources\n"
            )
        for mode_xg in (False, True):
            if mode_xg and not shutil.which("xcodegen"):
                continue
            errs_prec, _ = check_repository(prec_td, check_git_tracked=False, use_xcodegen=mode_xg)
            assert any("configFiles" in e and "ADR-0013" in e for e in errs_prec), (
                f"configFiles must fail closed for ADR-0013 (xcodegen={mode_xg}): {errs_prec}"
            )

        # 6f: Flat Sources/main.swift, Plugins/<name>, computed linkerSettings, Package@swift-*.swift,
        # $(inherited), overlapping [sdk=macosx*] vs non-matching [sdk=iphoneos*], and repeated #include.
        flat_td = os.path.join(td, "SwiftPMFlatAndPlugin")
        os.makedirs(os.path.join(flat_td, "Sources"))
        with open(os.path.join(flat_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(flat_td, "Sources", "main.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(flat_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "FlatPkg", targets: [.executableTarget(name: "Neutral")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_flat, _ = check_repository(flat_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Sources/main.swift" in e and "MacBridgeTransport" in e for e in errs_flat), (
                f"missed flat Sources/main.swift (swiftpm={mode_pm}): {errs_flat}"
            )

        plug_td = os.path.join(td, "SwiftPMPlugin")
        os.makedirs(os.path.join(plug_td, "Plugins", "Neutral"))
        with open(os.path.join(plug_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(plug_td, "Plugins", "Neutral", "Plugin.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(plug_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "PlugPkg", targets: [.plugin(name: "Neutral", capability: .buildTool())])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_plug, _ = check_repository(plug_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Plugins/Neutral/Plugin.swift" in e and "MacBridgeTransport" in e for e in errs_plug), (
                f"missed plugin Plugins/Neutral/Plugin.swift (swiftpm={mode_pm}): {errs_plug}"
            )

        comp_link_td = os.path.join(td, "SwiftPMComputedLinker")
        os.makedirs(os.path.join(comp_link_td, "Sources", "Neutral"))
        with open(os.path.join(comp_link_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(comp_link_td, "Sources", "Neutral", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Model {}\n")
        with open(os.path.join(comp_link_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let parts = ["Mac", "Bridge"]\n'
                "let package = Package(\n"
                '    name: "CompLinkPkg",\n'
                '    targets: [.target(name: "Neutral", linkerSettings: [.linkedLibrary(parts.joined())])]\n'
                ")\n"
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_cl, _ = check_repository(comp_link_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Package.swift" in e for e in errs_cl), (
                f"missed computed linkerSettings parts.joined() (swiftpm={mode_pm}): {errs_cl}"
            )

        ver_td = os.path.join(td, "SwiftPMVersionedManifest")
        os.makedirs(os.path.join(ver_td, "Sources", "Neutral"))
        with open(os.path.join(ver_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(ver_td, "Sources", "Neutral", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Model {}\n")
        with open(os.path.join(ver_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "VerPkg", targets: [.target(name: "Neutral")])\n'
            )
        with open(os.path.join(ver_td, "Package@swift-6.4.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "VerPkg", targets: [.target(name: "Neutral", linkerSettings: [.linkedLibrary("MacBridge")])])\n'
            )
        errs_ver_fb, _ = check_repository(ver_td, check_git_tracked=False, use_swiftpm=False)
        assert any("Package@swift-6.4.swift" in e for e in errs_ver_fb), (
            f"no-Swift fallback must fail closed on Package@swift-*.swift: {errs_ver_fb}"
        )

        # Dynamic/indirect XcodeGen build settings (`configFiles`, conditional `[...]`, `$` expansion
        # including Archive `$(ACTION)`, Catalyst, `$(inherited)`, `#include "Shared//Flags.xcconfig"`)
        # all fail closed deterministically across ALL PATH modes, and XcodeGen YAML fallback follows symlinks.
        adv_td = os.path.join(td, "XcodeBuildAdvanced")
        os.makedirs(os.path.join(adv_td, "Sources"))
        os.makedirs(os.path.join(adv_td, "Shared"))
        with open(os.path.join(adv_td, "Sources", "App.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct CleanApp {}\n")
        with open(os.path.join(adv_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)

        # 1) Archive $(ACTION) variable expansion in settings fails closed in all modes
        with open(os.path.join(adv_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: AdvApp\n"
                "targets:\n"
                "  Neutral:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    settings:\n"
                "      base:\n"
                "        NAME_build: Clean\n"
                "        SUFFIX_build: Framework\n"
                "        NAME_install: Mac\n"
                "        SUFFIX_install: Bridge\n"
                "        PRODUCT_NAME: $(NAME_$(ACTION))$(SUFFIX_$(ACTION))\n"
                "    sources:\n"
                "      - path: Sources\n"
            )
        for mode_xg in (False, True):
            if mode_xg and not shutil.which("xcodegen"):
                continue
            errs_act, _ = check_repository(adv_td, check_git_tracked=False, use_xcodegen=mode_xg)
            assert any("PRODUCT_NAME" in e and "ADR-0013" in e for e in errs_act), (
                f"must fail closed on Archive $(ACTION) setting (xcodegen={mode_xg}): {errs_act}"
            )

        # 2) Conditional [arch=x86_64] / [sdk=macosx*] settings fail closed in all modes
        with open(os.path.join(adv_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: AdvApp\n"
                "targets:\n"
                "  Neutral:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    settings:\n"
                "      base:\n"
                '        "SWIFT_ACTIVE_COMPILATION_CONDITIONS[arch=x86_64]": SAFE\n'
                "    sources:\n"
                "      - path: Sources\n"
            )
        for mode_xg in (False, True):
            if mode_xg and not shutil.which("xcodegen"):
                continue
            errs_cond, _ = check_repository(adv_td, check_git_tracked=False, use_xcodegen=mode_xg)
            assert any("conditional build-setting selector" in e and "ADR-0013" in e for e in errs_cond), (
                f"must fail closed on conditional selector (xcodegen={mode_xg}): {errs_cond}"
            )

        # 3) Symlinked XcodeGen source directory (`Sources/Linked -> ../Shared`) caught in BOTH xcodegen and YAML fallback
        with open(os.path.join(adv_td, "Shared", "Bridge.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        os.symlink(os.path.join("..", "Shared"), os.path.join(adv_td, "Sources", "Linked"))
        with open(os.path.join(adv_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: AdvApp\n"
                "targets:\n"
                "  Neutral:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    sources:\n"
                "      - path: Sources\n"
            )
        for mode_xg in (False, True):
            if mode_xg and not shutil.which("xcodegen"):
                continue
            errs_xgsym, _ = check_repository(adv_td, check_git_tracked=False, use_xcodegen=mode_xg)
            assert any("Bridge.swift" in e and "MacBridgeTransport" in e for e in errs_xgsym), (
                f"missed symlinked XcodeGen source dir (xcodegen={mode_xg}): {errs_xgsym}"
            )

        # 4) Leading-space XcodeGen source path (`" Space"` vs `"Space"`) AND external INFOPLIST_FILE
        sp_xg_td = os.path.join(td, "XcodeGenSpaceAndPlist")
        os.makedirs(os.path.join(sp_xg_td, " Space"))
        os.makedirs(os.path.join(sp_xg_td, "Space"))
        with open(os.path.join(sp_xg_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(sp_xg_td, " Space", "Bridge.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(sp_xg_td, "Space", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct Clean {}\n")
        with open(os.path.join(sp_xg_td, "Info.plist"), "wb") as fh:
            plistlib.dump(
                {
                    "CFBundleIdentifier": "dev.biocoach.macbridge",
                    "CFBundleDisplayName": "BioCoachMacBridge",
                },
                fh,
            )
        with open(os.path.join(sp_xg_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: SpaceApp\n"
                "targets:\n"
                "  Neutral:\n"
                "    type: application\n"
                "    platform: macOS\n"
                "    settings:\n"
                "      base:\n"
                "        GENERATE_INFOPLIST_FILE: NO\n"
                "        INFOPLIST_FILE: Info.plist\n"
                "    sources:\n"
                '      - " Space"\n'
            )
        for mode_xg in (False, True):
            if mode_xg and not shutil.which("xcodegen"):
                continue
            errs_spxg, _ = check_repository(sp_xg_td, check_git_tracked=False, use_xcodegen=mode_xg)
            assert any(" Space/Bridge.swift" in e and "MacBridgeTransport" in e for e in errs_spxg), (
                f"missed leading-space XcodeGen source dir (xcodegen={mode_xg}): {errs_spxg}"
            )
            assert any("Info.plist" in e and "BioCoachMacBridge" in e for e in errs_spxg), (
                f"missed external INFOPLIST_FILE MacBridge value (xcodegen={mode_xg}): {errs_spxg}"
            )

        # 5) File-dependent SwiftPM manifest (`import Foundation` + `FileManager` + ternary `?`) rejected in ALL modes
        fm_td = os.path.join(td, "SwiftPMFileManagerBranch")
        os.makedirs(os.path.join(fm_td, "Sources", "Neutral"))
        with open(os.path.join(fm_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(fm_td, "Sources", "Neutral", "main.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nprint(1)\n")
        with open(os.path.join(fm_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import Foundation\n"
                "import PackageDescription\n"
                'let flagged = FileManager.default.fileExists(atPath: "EnableCompanion")\n'
                'let name = flagged ? "BioCoachMac" + "Bridge" : "Neutral"\n'
                'let package = Package(name: "FmPkg", targets: [.executableTarget(name: name, path: "Sources/Neutral")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_fm, _ = check_repository(fm_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("import 'Foundation'" in e for e in errs_fm), (
                f"missed disallowed Foundation import in Package.swift (swiftpm={mode_pm}): {errs_fm}"
            )
            assert any("FileManager" in e for e in errs_fm), (
                f"missed FileManager in Package.swift (swiftpm={mode_pm}): {errs_fm}"
            )
            assert any("ternary `?`" in e for e in errs_fm), (
                f"missed ternary `?` branch in Package.swift (swiftpm={mode_pm}): {errs_fm}"
            )

        # 6) Array-valued INFOPLIST_FILE (`INFOPLIST_FILE: [Bundle.plist]`) fails closed in all modes
        arr_plist_td = os.path.join(td, "XcodeGenArrayPlist")
        os.makedirs(os.path.join(arr_plist_td, "Sources"))
        with open(os.path.join(arr_plist_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(arr_plist_td, "Sources", "App.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct Clean {}\n")
        with open(os.path.join(arr_plist_td, "Bundle.plist"), "wb") as fh:
            plistlib.dump({"CFBundleIdentifier": "dev.biocoach.macbridge"}, fh)
        with open(os.path.join(arr_plist_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: ArrPlistApp\n"
                "targets:\n"
                "  Neutral:\n"
                "    type: application\n"
                "    platform: macOS\n"
                "    settings:\n"
                "      base:\n"
                "        INFOPLIST_FILE: [Bundle.plist]\n"
                "    sources:\n"
                "      - path: Sources\n"
            )
        for mode_xg in (False, True):
            if mode_xg and not shutil.which("xcodegen"):
                continue
            errs_ap, _ = check_repository(arr_plist_td, check_git_tracked=False, use_xcodegen=mode_xg)
            assert any("INFOPLIST_FILE" in e and "non-string" in e for e in errs_ap), (
                f"missed array-valued INFOPLIST_FILE (xcodegen={mode_xg}): {errs_ap}"
            )

        # 7) Escaped tab in SwiftPM target path (`"Inputs\t"` vs `"Inputst"`) and inactive `#if arch(...)` branch
        tab_td = os.path.join(td, "SwiftPMTabEscape")
        os.makedirs(os.path.join(tab_td, "Inputs\t"))
        os.makedirs(os.path.join(tab_td, "Inputst"))
        with open(os.path.join(tab_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(tab_td, "Inputs\t", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(tab_td, "Inputst", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct Clean {}\n")
        with open(os.path.join(tab_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "TabPkg", targets: [.target(name: "Neutral", path: "Inputs\\t")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_tab, _ = check_repository(tab_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Inputs\t/Model.swift" in e and "MacBridgeTransport" in e for e in errs_tab), (
                f"missed escaped tab target path (swiftpm={mode_pm}): {errs_tab}"
            )

        arch_br_td = os.path.join(td, "SwiftPMInactiveBranch")
        os.makedirs(os.path.join(arch_br_td, "Current"))
        os.makedirs(os.path.join(arch_br_td, "Alternate"))
        with open(os.path.join(arch_br_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(arch_br_td, "Current", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct Clean {}\n")
        with open(os.path.join(arch_br_td, "Alternate", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(arch_br_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "#if arch(arm64)\n"
                'let package = Package(name: "ArchPkg", targets: [.target(name: "Neutral", path: "Current")])\n'
                "#else\n"
                'let package = Package(name: "ArchPkg", targets: [.target(name: "Neutral", path: "Alternate")])\n'
                "#endif\n"
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_ab, _ = check_repository(arch_br_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Alternate/Model.swift" in e and "MacBridgeTransport" in e for e in errs_ab), (
                f"missed inactive #if arch(...) target branch (swiftpm={mode_pm}): {errs_ab}"
            )
            assert not any("dynamic function call `arch" in e for e in errs_ab), (
                f"arch(...) directive predicate falsely flagged (swiftpm={mode_pm}): {errs_ab}"
            )

        # Clean counterpart of `#if arch(arm64)` manifest MUST pass in all modes!
        with open(os.path.join(arch_br_td, "Alternate", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct CleanAlt {}\n")
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_ab_clean, _ = check_repository(arch_br_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert errs_ab_clean == [], (
                f"clean #if arch(arm64) manifest falsely rejected (swiftpm={mode_pm}): {errs_ab_clean}"
            )

        # Clean parenthesized `#if (...)` and `#elseif (...)` MUST also pass in all modes!
        with open(os.path.join(arch_br_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "#if (arch(arm64) || os(macOS))\n"
                'let package = Package(name: "ArchPkg", targets: [.target(name: "Neutral", path: "Current")])\n'
                "#elseif (os(Linux))\n"
                'let package = Package(name: "ArchPkg", targets: [.target(name: "Neutral", path: "Alternate")])\n'
                "#else\n"
                'let package = Package(name: "ArchPkg", targets: [.target(name: "Neutral", path: "Alternate")])\n'
                "#endif\n"
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_grp, _ = check_repository(arch_br_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert errs_grp == [], (
                f"clean parenthesized #if/#elseif manifest falsely rejected (swiftpm={mode_pm}): {errs_grp}"
            )

        # 8) Multiline path with escaped `\n` AND `\u{2}` / `\u{1}` preserving exact characters and following spaces
        ml_esc_td = os.path.join(td, "SwiftPMMultilineEscapedNewline")
        os.makedirs(os.path.join(ml_esc_td, "Current"))
        os.makedirs(os.path.join(ml_esc_td, "Inputs\n    Tail"))
        os.makedirs(os.path.join(ml_esc_td, "Inputs\nTail"))
        os.makedirs(os.path.join(ml_esc_td, "Inputs\x02    Tail"))
        with open(os.path.join(ml_esc_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(ml_esc_td, "Current", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct Clean {}\n")
        with open(os.path.join(ml_esc_td, "Inputs\n    Tail", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(ml_esc_td, "Inputs\nTail", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct CleanNoIndent {}\n")
        with open(os.path.join(ml_esc_td, "Inputs\x02    Tail", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeService {}\n")
        with open(os.path.join(ml_esc_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "#if os(macOS)\n"
                'let package = Package(name: "MlPkg", targets: [.target(name: "Neutral", path: "Current")])\n'
                "#else\n"
                'let package = Package(name: "MlPkg", targets: [\n'
                '    .target(name: "Neutral", path: """\n'
                "    Inputs\\n    Tail\n"
                '    """),\n'
                '    .target(name: "U2Target", path: """\n'
                "    Inputs\\u{2}    Tail\n"
                '    """),\n'
                "])\n"
                "#endif\n"
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_ml, _ = check_repository(ml_esc_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Inputs\n    Tail/Model.swift" in e and "MacBridgeTransport" in e for e in errs_ml), (
                f"missed multiline escaped-newline path preserving spaces (swiftpm={mode_pm}): {errs_ml}"
            )
            assert any("Inputs\x02    Tail/Model.swift" in e and "MacBridgeService" in e for e in errs_ml), (
                f"missed multiline \\u{{2}} path without sentinel collision (swiftpm={mode_pm}): {errs_ml}"
            )

        # 9) Prohibited `while true {}` in Package.swift must reject immediately WITHOUT invoking SwiftPM
        # (proven via an observable `swift` stub), unset `${BIO_COACH_REVIEW_EXTRA_SOURCE}` optional source
        # and paired symlinked includes (`A/first.yml` & `B/first.yml` -> `common/first.yml`) must fail closed
        # in raw validation WITHOUT invoking XcodeGen (proven via an observable `xcodegen` stub), and include
        # cycles must fail closed cleanly.
        stub_bin = os.path.join(td, "StubBin")
        os.makedirs(stub_bin)
        swift_marker = os.path.join(td, "swift_stub_called")
        xg_marker = os.path.join(td, "xcodegen_stub_called")
        for tool_name, marker_path in (("swift", swift_marker), ("xcodegen", xg_marker)):
            stub_path = os.path.join(stub_bin, tool_name)
            with open(stub_path, "w", encoding="utf-8") as fh:
                fh.write(f'#!/bin/sh\necho invoked > "{marker_path}"\nexit 99\n')
            os.chmod(stub_path, 0o755)

        loop_td = os.path.join(td, "SwiftPMInfiniteLoop")
        os.makedirs(os.path.join(loop_td, "Sources", "Neutral"))
        with open(os.path.join(loop_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(loop_td, "Sources", "Neutral", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Clean {}\n")
        with open(os.path.join(loop_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "LoopPkg", targets: [.target(name: "Neutral")])\n'
                "while true {}\n"
            )
        prev_path = os.environ.get("PATH", "")
        os.environ["PATH"] = f"{stub_bin}{os.pathsep}{prev_path}"
        try:
            for mode_pm in (False, True):
                errs_loop, _ = check_repository(loop_td, check_git_tracked=False, use_swiftpm=mode_pm)
                assert any("runtime control flow `while`" in e for e in errs_loop), (
                    f"failed to reject while true {{}} lexically before SwiftPM (swiftpm={mode_pm}): {errs_loop}"
                )
                assert not os.path.exists(swift_marker), (
                    f"SwiftPM stub was invoked despite lexical violation (swiftpm={mode_pm})"
                )
        finally:
            os.environ["PATH"] = prev_path

        env_src_td = os.path.join(td, "XcodeGenUnsetEnvSource")
        os.makedirs(os.path.join(env_src_td, "Sources"))
        with open(os.path.join(env_src_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(env_src_td, "Sources", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Clean {}\n")
        with open(os.path.join(env_src_td, "Transport.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct MacBridgeTransport {}\n")
        with open(os.path.join(env_src_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "name: EnvSrcApp\n"
                "targets:\n"
                "  Neutral:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    sources:\n"
                "      - path: Sources\n"
                '      - path: "${BIO_COACH_REVIEW_EXTRA_SOURCE}"\n'
                "        optional: true\n"
            )
        os.environ.pop("BIO_COACH_REVIEW_EXTRA_SOURCE", None)
        os.environ["PATH"] = f"{stub_bin}{os.pathsep}{prev_path}"
        try:
            for mode_xg in (False, True):
                errs_es, _ = check_repository(env_src_td, check_git_tracked=False, use_xcodegen=mode_xg)
                assert any("BIO_COACH_REVIEW_EXTRA_SOURCE" in e for e in errs_es), (
                    f"unset env optional source escaped ADR-0013 guard (xcodegen={mode_xg}): {errs_es}"
                )
                assert not os.path.exists(xg_marker), (
                    f"XcodeGen stub was invoked despite raw validation error (xcodegen={mode_xg})"
                )
        finally:
            os.environ["PATH"] = prev_path

        # Paired symlinked includes (`A/first.yml` and `B/first.yml` -> `../common/first.yml`):
        # both resolve `second.yml` relative to their own symlink directory, so `B/second.yml` must be scanned.
        sym_inc_td = os.path.join(td, "XcodeGenSymlinkIncludes")
        os.makedirs(os.path.join(sym_inc_td, "A"))
        os.makedirs(os.path.join(sym_inc_td, "B"))
        os.makedirs(os.path.join(sym_inc_td, "common"))
        with open(os.path.join(sym_inc_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(sym_inc_td, "A", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct CleanA {}\n")
        with open(os.path.join(sym_inc_td, "B", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct CleanB {}\n")
        with open(os.path.join(sym_inc_td, "B", "Hidden.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct MacBridgeTransport {}\n")
        with open(os.path.join(sym_inc_td, "common", "first.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - second.yml\n")
        with open(os.path.join(sym_inc_td, "A", "second.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "targets:\n"
                "  NeutralA:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    sources:\n"
                "      - path: Clean.swift\n"
            )
        with open(os.path.join(sym_inc_td, "B", "second.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "targets:\n"
                "  NeutralB:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    sources:\n"
                "      - path: Clean.swift\n"
                '      - path: "${BIO_COACH_REVIEW_EXTRA_SOURCE}"\n'
                "        optional: true\n"
            )
        os.symlink(os.path.join("..", "common", "first.yml"), os.path.join(sym_inc_td, "A", "first.yml"))
        os.symlink(os.path.join("..", "common", "first.yml"), os.path.join(sym_inc_td, "B", "first.yml"))
        with open(os.path.join(sym_inc_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write("name: SymIncApp\ninclude:\n  - A/first.yml\n  - B/first.yml\n")
        os.environ.pop("BIO_COACH_REVIEW_EXTRA_SOURCE", None)
        os.environ["PATH"] = f"{stub_bin}{os.pathsep}{prev_path}"
        try:
            for mode_xg in (False, True):
                errs_si, _ = check_repository(sym_inc_td, check_git_tracked=False, use_xcodegen=mode_xg)
                assert any("B/second.yml" in e and "BIO_COACH_REVIEW_EXTRA_SOURCE" in e for e in errs_si), (
                    f"paired symlink include missed B/second.yml env var (xcodegen={mode_xg}): {errs_si}"
                )
                assert not os.path.exists(xg_marker), (
                    f"XcodeGen stub was invoked despite paired symlink raw error (xcodegen={mode_xg})"
                )
        finally:
            os.environ["PATH"] = prev_path

        # Include cycle (`a.yml` <-> `b.yml`) must fail closed without infinite recursion.
        cyc_inc_td = os.path.join(td, "XcodeGenIncludeCycle")
        os.makedirs(cyc_inc_td)
        with open(os.path.join(cyc_inc_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(cyc_inc_td, "a.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - b.yml\n")
        with open(os.path.join(cyc_inc_td, "b.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - a.yml\n")
        with open(os.path.join(cyc_inc_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write("name: CycApp\ninclude:\n  - a.yml\n")
        errs_cyc, _ = check_repository(cyc_inc_td, check_git_tracked=False, use_xcodegen=True)
        assert any("cyclic XcodeGen" in e for e in errs_cyc), (
            f"include cycle did not report cyclic XcodeGen error: {errs_cyc}"
        )

        # Acyclic nested symlink alias (`A/first.yml` and `A/next/first.yml` -> `common/first.yml`
        # terminating at regular leaf `A/next/next/first.yml`) must NOT report a false cycle.
        acyc_td = os.path.join(td, "XcodeGenAcyclicNestedSymlink")
        os.makedirs(os.path.join(acyc_td, "A", "next", "next"))
        os.makedirs(os.path.join(acyc_td, "common"))
        with open(os.path.join(acyc_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(acyc_td, "A", "next", "next", "Leaf.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct CleanLeaf {}\n")
        with open(os.path.join(acyc_td, "common", "first.yml"), "w", encoding="utf-8") as fh:
            fh.write("include:\n  - next/first.yml\n")
        with open(os.path.join(acyc_td, "A", "next", "next", "first.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "targets:\n"
                "  LeafTarget:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    sources:\n"
                "      - path: Leaf.swift\n"
            )
        os.symlink(os.path.join("..", "common", "first.yml"), os.path.join(acyc_td, "A", "first.yml"))
        os.symlink(os.path.join("..", "..", "common", "first.yml"), os.path.join(acyc_td, "A", "next", "first.yml"))
        with open(os.path.join(acyc_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write("name: AcycApp\ninclude:\n  - A/first.yml\n")
        acyc_raw_errs: list[str] = []
        inspect_raw_xcodegen_env_vars(os.path.join(acyc_td, "project.yml"), acyc_raw_errs)
        assert acyc_raw_errs == [], (
            f"acyclic nested symlink alias falsely flagged in raw scan: {acyc_raw_errs}"
        )
        if shutil.which("xcodegen"):
            errs_acyc, _ = check_repository(acyc_td, check_git_tracked=False, use_xcodegen=True)
            assert errs_acyc == [], (
                f"acyclic nested symlink alias failed full check: {errs_acyc}"
            )

        # Quoted include booleans (`relativePaths: "false"`, `enable: "false"` / `"true"`):
        # must match XcodeGen NSString.boolValue coercion in raw validation and full check.
        qbool_td = os.path.join(td, "XcodeGenQuotedIncludeBools")
        os.makedirs(os.path.join(qbool_td, "A"))
        with open(os.path.join(qbool_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(qbool_td, "A", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct CleanRoot {}\n")
        with open(os.path.join(qbool_td, "second.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "targets:\n"
                "  RootTarget:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    sources:\n"
                "      - path: Clean.swift\n"
            )
        with open(os.path.join(qbool_td, "A", "first.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "include:\n"
                "  - path: second.yml\n"
                '    relativePaths: "false"\n'
                '    enable: "true"\n'
                "  - path: nonexistent-disabled.yml\n"
                '    enable: "false"\n'
            )
        with open(os.path.join(qbool_td, "project.yml"), "w", encoding="utf-8") as fh:
            fh.write("name: QBoolApp\ninclude:\n  - A/first.yml\n")
        qbool_raw_errs: list[str] = []
        inspect_raw_xcodegen_env_vars(os.path.join(qbool_td, "project.yml"), qbool_raw_errs)
        assert qbool_raw_errs == [], (
            f"quoted relativePaths/enable booleans falsely flagged in raw scan: {qbool_raw_errs}"
        )
        if shutil.which("xcodegen"):
            errs_qb, _ = check_repository(qbool_td, check_git_tracked=False, use_xcodegen=True)
            assert errs_qb == [], (
                f"quoted relativePaths/enable booleans failed full check: {errs_qb}"
            )
        # Adding an env var in root `second.yml` must be caught through `relativePaths: "false"`.
        with open(os.path.join(qbool_td, "second.yml"), "w", encoding="utf-8") as fh:
            fh.write(
                "targets:\n"
                "  RootTarget:\n"
                "    type: framework\n"
                "    platform: macOS\n"
                "    sources:\n"
                "      - path: Clean.swift\n"
                '      - path: "${BIO_COACH_REVIEW_EXTRA_SOURCE}"\n'
                "        optional: true\n"
            )
        qbool_bad_errs: list[str] = []
        inspect_raw_xcodegen_env_vars(os.path.join(qbool_td, "project.yml"), qbool_bad_errs)
        assert any("second.yml" in e and "BIO_COACH_REVIEW_EXTRA_SOURCE" in e for e in qbool_bad_errs), (
            f"quoted relativePaths: \"false\" missed env var in root second.yml: {qbool_bad_errs}"
        )

        # 6i: SwiftPM base-priority order (`Sources/Model.swift` beats `Source/Neutral/Model.swift`)
        # and environment-dependent `Context` (including via `typealias ManifestContext = Context`).
        prio_td = os.path.join(td, "SwiftPMRootPriority")
        os.makedirs(os.path.join(prio_td, "Sources"))
        os.makedirs(os.path.join(prio_td, "Source", "Neutral"))
        with open(os.path.join(prio_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(prio_td, "Sources", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(prio_td, "Source", "Neutral", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Clean {}\n")
        with open(os.path.join(prio_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "PrioPkg", targets: [.target(name: "Neutral")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_prio, _ = check_repository(prio_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Sources/Model.swift" in e and "MacBridgeTransport" in e for e in errs_prio), (
                f"missed higher-priority Sources/Model.swift over Source/Neutral (swiftpm={mode_pm}): {errs_prio}"
            )

        env_td = os.path.join(td, "SwiftPMEnvBranch")
        os.makedirs(os.path.join(env_td, "Sources", "Neutral"))
        with open(os.path.join(env_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(env_td, "Sources", "Neutral", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Clean {}\n")
        with open(os.path.join(env_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "typealias ManifestContext = Context\n"
                'let links: [LinkerSetting] = ManifestContext.environment["BIOCOACH_REVIEW_BRANCH"] == "1"\n'
                '    ? [.linkedLibrary("Mac" + "BridgeTransport")] : []\n'
                'let package = Package(name: "EnvPkg", targets: [.target(name: "Neutral", linkerSettings: links)])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_env, _ = check_repository(env_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Context" in e and "ADR-0013" in e for e in errs_env), (
                f"missed aliased Context.environment branch in Package.swift (swiftpm={mode_pm}): {errs_env}"
            )

        # 6h: Leading-space SwiftPM filename, symlinked source directory in no-Swift fallback,
        # and local SwiftPM package dependency (`.package(path: "Fixtures/Local")`).
        space_td = os.path.join(td, "SwiftPMLeadingSpace")
        os.makedirs(os.path.join(space_td, "Sources", "Neutral"))
        with open(os.path.join(space_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(space_td, "Sources", "Neutral", " Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(space_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "SpacePkg", targets: [.target(name: "Neutral")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_sp, _ = check_repository(space_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any(" Model.swift" in e and "MacBridgeTransport" in e for e in errs_sp), (
                f"missed leading-space SwiftPM filename (swiftpm={mode_pm}): {errs_sp}"
            )

        sym_td = os.path.join(td, "SwiftPMSymlinkDir")
        os.makedirs(os.path.join(sym_td, "Sources", "Neutral"))
        os.makedirs(os.path.join(sym_td, "Shared"))
        with open(os.path.join(sym_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(sym_td, "Sources", "Neutral", "Clean.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Clean {}\n")
        with open(os.path.join(sym_td, "Shared", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        os.symlink(os.path.join("..", "..", "Shared"), os.path.join(sym_td, "Sources", "Neutral", "Linked"))
        with open(os.path.join(sym_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "SymPkg", targets: [.target(name: "Neutral")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_sym, _ = check_repository(sym_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Model.swift" in e and "MacBridgeTransport" in e for e in errs_sym), (
                f"missed symlinked source dir (swiftpm={mode_pm}): {errs_sym}"
            )

        loc_td = os.path.join(td, "SwiftPMLocalDep")
        os.makedirs(os.path.join(loc_td, "Sources", "Root"))
        os.makedirs(os.path.join(loc_td, "Fixtures", "Local", "Sources", "Local"))
        with open(os.path.join(loc_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(loc_td, "Sources", "Root", "Root.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Local\npublic struct Root {}\n")
        with open(os.path.join(loc_td, "Fixtures", "Local", "Sources", "Local", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct MacBridgeTransport {}\n")
        with open(os.path.join(loc_td, "Fixtures", "Local", "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "let package = Package(\n"
                '    name: "Local",\n'
                '    products: [.library(name: "Local", targets: ["Local"])],\n'
                '    targets: [.target(name: "Local")]\n'
                ")\n"
            )
        with open(os.path.join(loc_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                "let package = Package(\n"
                '    name: "RootPkg",\n'
                '    dependencies: [.package(path: "Fixtures/Local")],\n'
                '    targets: [.target(name: "Root", dependencies: [.product(name: "Local", package: "Local")])]\n'
                ")\n"
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_loc, _ = check_repository(loc_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Fixtures/Local/Sources/Local/Model.swift" in e and "MacBridgeTransport" in e for e in errs_loc), (
                f"missed local SwiftPM dependency source (swiftpm={mode_pm}): {errs_loc}"
            )

        # 6g: Nested flat target (`Sources/Nested/Model.swift`), computed C define (`var`/`+=`/`to:`),
        # and clean `Package@swift-6.4.swift` masking retired `Package.swift` (caught in ALL modes).
        nested_td = os.path.join(td, "SwiftPMNestedFlat")
        os.makedirs(os.path.join(nested_td, "Sources", "Nested"))
        with open(os.path.join(nested_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(nested_td, "Sources", "Nested", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\nstruct MacBridgeTransport {}\n")
        with open(os.path.join(nested_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "NestedPkg", targets: [.target(name: "Neutral")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_nf, _ = check_repository(nested_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Sources/Nested/Model.swift" in e and "MacBridgeTransport" in e for e in errs_nf), (
                f"missed nested flat Sources/Nested/Model.swift (swiftpm={mode_pm}): {errs_nf}"
            )

        cdef_td = os.path.join(td, "SwiftPMCDefine")
        os.makedirs(os.path.join(cdef_td, "Sources", "CLib", "include"))
        with open(os.path.join(cdef_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(cdef_td, "Sources", "CLib", "include", "clib.h"), "w", encoding="utf-8") as fh:
            fh.write("int clib_noop(void);\n")
        with open(os.path.join(cdef_td, "Sources", "CLib", "clib.c"), "w", encoding="utf-8") as fh:
            fh.write("int clib_noop(void) { return 0; }\n")
        with open(os.path.join(cdef_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'var value = "Mac"\n'
                'value += "Bridge"\n'
                "let package = Package(\n"
                '    name: "CPkg",\n'
                '    targets: [.target(name: "CLib", cSettings: [.define("MARKER", to: value)])]\n'
                ")\n"
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_cd, _ = check_repository(cdef_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Package.swift" in e for e in errs_cd), (
                f"missed computed C define (swiftpm={mode_pm}): {errs_cd}"
            )

        # Clean Package@swift-6.4.swift masking retired base Package.swift must fail in ALL modes.
        mask_td = os.path.join(td, "SwiftPMMaskedBase")
        os.makedirs(os.path.join(mask_td, "Sources", "Neutral"))
        with open(os.path.join(mask_td, "monorepo.json"), "w", encoding="utf-8") as fh:
            json.dump({"layers": [], "modules": {}}, fh)
        with open(os.path.join(mask_td, "Sources", "Neutral", "Model.swift"), "w", encoding="utf-8") as fh:
            fh.write("import Foundation\npublic struct Model {}\n")
        with open(os.path.join(mask_td, "Package.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "MaskPkg", targets: [.target(name: "Neutral", linkerSettings: [.linkedLibrary("MacBridge")])])\n'
            )
        with open(os.path.join(mask_td, "Package@swift-6.4.swift"), "w", encoding="utf-8") as fh:
            fh.write(
                "// swift-tools-version: 6.0\n"
                "import PackageDescription\n"
                'let package = Package(name: "MaskPkg", targets: [.target(name: "Neutral")])\n'
            )
        for mode_pm in (False, True):
            if mode_pm and not shutil.which("swift"):
                continue
            errs_mask, _ = check_repository(mask_td, check_git_tracked=False, use_swiftpm=mode_pm)
            assert any("Package@swift-6.4.swift" in e for e in errs_mask), (
                f"clean version override masked retired Package.swift (swiftpm={mode_pm}): {errs_mask}"
            )

    print("Architecture linter self-tests passed (6/6 suites).")


if cli_args == ["--verify"]:
    run_self_tests()
    sys.exit(0)
elif cli_args:
    sys.stderr.write(f"Unknown arguments: {' '.join(cli_args)} (expected none or --verify)\n")
    sys.exit(2)

errors, module_count = check_repository(repo_root, check_git_tracked=True)
if errors:
    for err in errors:
        sys.stderr.write(f"ARCH ERROR: {err}\n")
    sys.stderr.write(f"Architecture check failed with {len(errors)} violation(s).\n")
    sys.exit(1)

print(f"Architecture and monorepo DAG verified ({module_count} modules, 0 cycles, 0 violations).")
PY
