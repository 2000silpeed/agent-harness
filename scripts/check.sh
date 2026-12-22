#!/usr/bin/env bash
# 하네스를 고친 뒤 돌리는 점검. 임시 폴더에 설치해 보고, 단계 진행·훅·문서 일치를 확인한다.
#   bash scripts/check.sh      # 모두 통과하면 종료 코드 0, 하나라도 실패하면 1
# 모델을 부르지 않는다. 훅이 실제 세션에서 막는지는 여기서 확인하지 못한다.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail=0
ok()  { echo "통과  $1"; }
bad() { echo "실패  $1"; fail=1; }
expect() {  # $1=이름, $2=기대 종료 코드, $3=실제
  [[ "$2" == "$3" ]] && ok "$1" || bad "$1 (기대 $2, 실제 $3)"
}

# 1) 설치
bash "$REPO/scripts/install.sh" "$TMP/full" >/dev/null;               expect "전체 설치" 0 $?
bash "$REPO/scripts/install.sh" --claude-only "$TMP/claude" >/dev/null; expect "--claude-only 설치" 0 $?
[[ ! -e "$TMP/claude/harness" ]] && ok "--claude-only에 방법론 도구가 없다" || bad "--claude-only에 harness/가 설치됐다"
echo "내가 고친 줄" >> "$TMP/full/CLAUDE.md"; cp "$TMP/full/CLAUDE.md" "$TMP/mine.md"
bash "$REPO/scripts/install.sh" "$TMP/full" >/dev/null
cmp -s "$TMP/mine.md" "$TMP/full/CLAUDE.md" && ok "다시 설치해도 고친 파일을 덮어쓰지 않는다" || bad "재설치가 CLAUDE.md를 바꿨다"

# 2) 단계: 선행 단계가 안 끝나면 거절하고, S0부터 S8까지 넘어간다
cd "$TMP/full" || exit 1
bash harness/scripts/start-phase.sh 1 >/dev/null; expect "S0 전에 S1 시작을 거절한다" 2 $?
moved=0
for n in 0 1 2 3 4 5 6 7 8; do
  bash harness/scripts/start-phase.sh "$n" >/dev/null || { moved=1; break; }
  for f in design/0"$n"-*.md; do sed -i.bak 's/^- \[ \]/- [x]/' "$f"; rm -f "$f.bak"; done
  if [[ "$n" == 0 ]]; then
    out="$(bash harness/scripts/phase.sh)"
    grep -q '병렬 가능' <<<"$out" && ok "S0 뒤에 병렬 가능 단계를 보여준다" || bad "S1·S2 병렬 표시가 없다"
  fi
done
expect "S0~S8 진행" 0 "$moved"
out="$(bash harness/scripts/phase.sh)"
grep -q '모든 단계' <<<"$out" && ok "모두 끝나면 완료로 보인다" || bad "완료 표시가 없다"

# 3) 훅: 정상·위반·깨진 입력
export CLAUDE_PROJECT_DIR="$TMP/full"
hook() { printf '%s' "$2" | python3 ".claude/hooks/$1" >/dev/null 2>&1; echo $?; }
expect "plan_gate 정상(문서)"       0 "$(hook plan_gate.py '{"tool_name":"Write","tool_input":{"file_path":"'"$PWD"'/README.md"}}')"
expect "plan_gate 위반(승인 없음)"  2 "$(hook plan_gate.py '{"tool_name":"Edit","tool_input":{"file_path":"'"$PWD"'/src/a.py"}}')"
expect "plan_gate 보호 경로"        2 "$(hook plan_gate.py '{"tool_name":"Edit","tool_input":{"file_path":"'"$PWD"'/.claude/hooks/README.md"}}')"
expect "plan_gate 깨진 입력"        2 "$(hook plan_gate.py '[]')"
expect "test_after_edit 깨진 입력"  0 "$(hook test_after_edit.py '[]')"
expect "stop_check 깨진 입력"       0 "$(hook stop_check.py '{broken')"

# 4) 문서 일치: JSON, 스킬 이름, 스킬 참조, 완료 기준, 상대 링크, 연결된 훅 파일
python3 - "$REPO" <<'PY' || fail=1
import json, pathlib, re, subprocess, sys
root = pathlib.Path(sys.argv[1]); errors = []
files = [root / f for f in subprocess.run(
    ["git", "-C", str(root), "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
    capture_output=True, text=True, check=True).stdout.split("\0") if f and (root / f).is_file()]
read = lambda p: p.read_text(encoding="utf-8")

for p in files:
    if p.suffix == ".json":
        try: json.loads(read(p))
        except ValueError as e: errors.append(f"JSON 오류 {p.relative_to(root)}: {e}")

skills = set()
for p in (root / "kit/.claude/skills").glob("*/SKILL.md"):
    skills.add(p.parent.name)
    head = read(p).split("---")[1]
    name = re.search(r"^name:\s*(\S+)", head, re.M); desc = re.search(r"^description:\s*(.+)", head, re.M)
    if not name or name[1] != p.parent.name: errors.append(f"스킬 이름과 폴더가 다르다: {p.parent.name}")
    if not desc or len(desc[1]) > 1536: errors.append(f"스킬 설명이 없거나 1,536자를 넘는다: {p.parent.name}")
for m in re.findall(r'^\s*"\d\|(.+)"', read(root / "kit/harness/scripts/stages.sh"), re.M):
    for s in m.split("|")[-1].split(","):
        if s.strip() not in skills | {"-"}: errors.append(f"stages.sh가 없는 스킬을 가리킨다: {s.strip()}")

gates = lambda text: re.findall(r"^- \[ \] (.+?)\s*$", text, re.M)
method = re.split(r"^## (?=S\d)", read(root / "kit/harness/METHOD.md"), flags=re.M)
for t in sorted((root / "kit/harness/templates").glob("0[0-8]-*.md")):
    n = int(t.name[:2])
    want = gates(read(t).split("\n## 완료 기준", 1)[1].split("\n## ")[0])
    sec = next((s for s in method if s.startswith(f"S{n}")), "")
    got = gates(sec.split("**완료 기준**", 1)[-1].split("\n**")[0])
    if not want or want != got: errors.append(f"S{n} 완료 기준이 템플릿과 METHOD.md에서 다르다")

for p in files:
    if p.suffix != ".md" or "research" in p.relative_to(root).parts: continue
    text = re.sub(r"```.*?```|`[^`\n]*`", "", read(p), flags=re.S)
    for link in re.findall(r"\]\(([^)\s]+)\)", text):
        if re.match(r"[a-z]+:|#", link): continue
        if not (p.parent / link.split("#")[0]).exists(): errors.append(f"끊긴 링크 {p.relative_to(root)} → {link}")

for f in re.findall(r"\.claude/hooks/([\w.]+)", read(root / "claude-setup/hooks/settings.example.json")):
    if "." in f and not (root / "claude-setup/hooks" / f).exists(): errors.append(f"설정 예시가 없는 훅을 가리킨다: {f}")

for e in errors: print("실패 ", e)
if not errors: print("통과  JSON·스킬·완료 기준·링크·훅 연결")
sys.exit(bool(errors))
PY

if (( fail )); then echo "== 실패한 항목이 있다"; else echo "== 모두 통과"; fi
exit "$fail"
