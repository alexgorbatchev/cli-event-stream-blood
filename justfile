blood := env_var_or_default("BLOOD", home_directory() / ".blood/bin/blood")

default:
    @just --list

setup:
    "{{ blood }}" --version

test *args:
    "{{ blood }}" test --timeout 7 {{ args }}

test-affected base="origin/main":
    #!/usr/bin/env bash
    set -euo pipefail
    merge_base=$(git merge-base "{{ base }}" HEAD)
    changed=$(git diff --no-renames --name-only "$merge_base" -- '*.blood' '*.c' '*.h' package.lock justfile)
    if [[ -z "$changed" ]]; then
        printf '%s\n' 'No cli_event_stream tests affected.'
    else
        printf 'Testing cli_event_stream because these inputs changed:\n%s\n' "$changed"
        just test
    fi

check:
    "{{ blood }}" check
    "{{ blood }}" lint
    clang -std=c11 -Wall -Wextra -Werror -fsyntax-only descriptor.c
    just test
