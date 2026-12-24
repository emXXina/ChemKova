#!/bin/sh
# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

# A Claude Code hook (PreToolUse, for Bash and PowerShell) that refuses a
# flutter test or dart test on Windows that doesn't run through capped.ps1
# or check.ps1, as a test in an endless loop once took all the memory without them. It
# gets the tool call as JSON on its input; exit code 2 refuses the call and
# shows Claude the message. Tests in WSL pass, as WSL has its own limit.

input=$(cat)
if printf '%s' "$input" | grep -Eq '(flutter|dart)(\.bat|\.exe)?[[:space:]]+test([^[:alnum:]_/.\\-]|$)' &&
    ! printf '%s' "$input" | grep -Eq 'capped\.ps1|check\.ps1|(^|[^[:alnum:]])wsl(\.exe)?[[:space:]]'; then
    echo 'Refused: tests on Windows run only under the memory cap. From apps/chemkova: powershell -NoProfile -File tool/capped.ps1 flutter test <file>, or tool/check.ps1 -NoRun for everything. Probes also log each input to a file before using it.' >&2
    exit 2
fi
exit 0
