#!/bin/bash
# Design lint (docs/03-design-spec.md §8.1). Runs as the first build phase.
set -u

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app="$root/BookReader"
status=0

# check <extended-regex> [<file-path-regex to exempt>]
check() {
    local pattern="$1" allow="${2:-^$}" hit file
    while IFS= read -r hit; do
        file="${hit%%:*}"
        [[ $file =~ $allow ]] && continue
        printf 'design-lint: %s\n' "$hit" >&2
        status=1
    done < <(grep -rnE --include='*.swift' -e "$pattern" "$app" 2>/dev/null)
}

check 'variant: \.outline'
check 'Color\(red:'                  'DesignSystem/'
check '\.font\(\.system\('           'DesignSystem/|FLXReading'
check '\.shadow\('                   'DesignSystem/Tokens/FLXShadow\.swift$'
check '\.overlay\(RoundedRectangle.*stroke'
check '\.border\('

if (( status != 0 )); then
    echo "design-lint: banned design pattern above — see docs/03-design-spec.md §8.1" >&2
    exit 1
fi
echo "design-lint: clean"
