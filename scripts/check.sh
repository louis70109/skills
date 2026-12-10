#!/usr/bin/env bash
# Check that the files of this repo agree with each other. Run from any folder.
# Bash only (no jq, no grep -P), so it runs in Git Bash and on macOS.
set -u
cd "$(dirname "$0")/.." || exit 1

fail=0
ok()  { echo "ok:   $*"; }
bad() { echo "FAIL: $*"; fail=1; }
# check "<label>" "<expected>" "<actual>": two newline lists, compared as sets
same() {
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1"; diff <(echo "$2") <(echo "$3") | sed 's/^/        /'; fi
}
block() { sed -n '/<!-- louis70109\/skills:start -->/,/<!-- louis70109\/skills:end -->/p' "$1"; }
# upstream.json is one key per line. Print field $2 of the entry whose dest is $1.
upstream() { awk -v d="$1" -v k="$2" -F'"' '$2=="dest"{cur=$4} cur==d && $2==k{print $4}' upstream.json; }

# Skills with no routing row (AGENTS.md rule 2).
no_row="skill-router asd-ste100"
dirs="$(ls skills | sort)"
rows="$(awk -F'|' '/^\| [0-9]+ \|/{print $5}' skills/skill-router/SKILL.md | grep -o '`[a-z0-9-]*`' | tr -d '`' | sort -u)"
external="$(awk -F'"' '$2=="dest"{d=$4} $2=="mode" && $4=="external"{print d}' upstream.json | sort)"

# 1. AGENTS.md block == repo-memory section 5
same "AGENTS.md block equals repo-memory section 5" "$(block AGENTS.md)" "$(block skills/repo-memory/SKILL.md)"

# 2. Own skills: name, EN+ZH description, STE sentence
before=$fail
for d in $dirs; do
  [ "$(upstream "skills/$d" mode)" = sync ] && continue   # exact copy of upstream
  f="skills/$d/SKILL.md"
  fm="$(awk '/^---$/{n++; next} n==1' "$f")"
  [ "$(echo "$fm" | sed -n 's/^name: *//p')" = "$d" ] || bad "$d: front matter name is not '$d'"
  desc="$(echo "$fm" | sed -n 's/^description: *//p')"
  [ -n "$desc" ] || bad "$d: no description"
  # CJK ideographs are UTF-8 lead bytes E4-E9. Works with BSD and GNU grep.
  echo "$desc" | LC_ALL=C grep -q $'[\xe4-\xe9]' || bad "$d: description has no Chinese"
  echo "$desc" | LC_ALL=C grep -q '[A-Za-z]' || bad "$d: description has no English"
  # ste-zh is the skill that the sentence points to.
  [ "$d" = ste-zh ] && continue
  first="$(awk '/^---$/{n++; next} n>=2 && NF && !/^# /{print; exit}' "$f")"
  case "$first" in "Write in STE. See \`ste-zh\`."*) ;; *) bad "$d: body does not start with the STE sentence";; esac
done
[ "$fail" = "$before" ] && ok "own skills have name, EN+ZH description, STE sentence"

# 3. Routing table rows == skills folders (minus skills with no row); external rows have no folder
want="$(echo "$dirs" | grep -vxF "$(echo $no_row | tr ' ' '\n')")"
same "routing table rows equal skills/ (without $no_row)" "$want" "$(comm -23 <(echo "$rows") <(echo "$external"))"
for e in $external; do echo "$rows" | grep -qx "$e" && ok "external skill $e has a row" || bad "external skill $e has no row"; done

# 4. README: skills table and both install lines list the same skills as skills/
want_readme="$(printf '%s\n%s\n' "$dirs" "$external" | sort)"
same "README skills table equals skills/ plus external" "$want_readme" \
  "$(sed -n 's/^| `\([a-z0-9-]*\)` |.*/\1/p' README.md | sort)"
want_install="$(echo "$dirs" | grep -vxF asd-ste100)"
n=0
while IFS= read -r line; do
  n=$((n + 1))
  same "README install line $n equals skills/ (without asd-ste100)" "$want_install" \
    "$(echo "$line" | grep -o 'louis70109/skills/skills/[a-z0-9-]*' | sed 's|.*/||' | sort)"
done < <(grep '^apm install .*louis70109/skills/skills/' README.md)
[ "$n" -ge 2 ] || bad "README has $n install lines, expected at least 2"

# 5. README commit == upstream.json commit (external skills)
for e in $external; do
  pin="$(upstream "$e" commit)"
  found="$(grep -o "$(basename "$e")#[0-9a-f]\{40\}" README.md | sed 's/.*#//' | sort -u)"
  same "README commit of $e equals upstream.json" "$pin" "$found"
done

exit "$fail"
