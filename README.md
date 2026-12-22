# agent-harness

에이전트 개발 하네스다. 세 가지를 담는다.

| 축 | 질문 | 읽을 문서 |
|---|---|---|
| ① 내 Claude 세팅 | 내 Claude Code를 어떻게 세팅해서 쓰면 좋은가 | [`claude-setup/GUIDE.md`](claude-setup/GUIDE.md) |
| ② 코딩 에이전트 구축 | 어떤 순서로 만들고, 단계마다 무엇을 고민하고, 어떻게 검증하고, 언제 끝났다고 보고, 무엇을 병렬로 할 수 있는가 | [`kit/harness/METHOD.md`](kit/harness/METHOD.md), 통과해야 할 기준은 [`kit/harness/CRITERIA.md`](kit/harness/CRITERIA.md) |
| ③ ERP 어시스턴트 구축 | 사내 지식 검색을 바탕으로 ERP의 소스 분석·수정, 데이터 추출, 화면 조작까지 하는 사내 어시스턴트를 같은 틀로 어떻게 만드는가 | [`kit/harness/METHOD-erp.md`](kit/harness/METHOD-erp.md), SAP에서의 구체 방법은 [`kit/harness/bases/sap.md`](kit/harness/bases/sap.md), 접속할 수 있는 환경에서 이어서 할 일은 [`kit/harness/bases/sap-connected.md`](kit/harness/bases/sap-connected.md) |

세 문서 모두 단계마다 **왜 / 고민할 것 / 진행 / 검증 / 끝났다는 기준 / 순서와 병렬**을 적었다. 특정 프레임워크를 전제하지 않는다. 내용은 공식 문서와 공개 1차 자료로 점검했고, 숫자 옆의 "(제안값)"은 자료에서 나온 값이 아니라 시작점으로 잡은 값이다.

## 구성

```
agent-harness/
├── claude-setup/           # 축 ①
│   ├── GUIDE.md            # A0~A10: 전역 정리 → 지침 → 설정 → 기록 → 스킬 → 훅 → 검증, 승격 규칙
│   ├── templates/          # CLAUDE.md, 경로 규칙, 설정 파일, MCP 설정 예시
│   └── hooks/              # 필요할 때 켜는 훅 예시 (계획 승인 게이트, 수정 후 테스트, 끝내기 전 확인, 상태줄)
├── kit/                    # 축 ②: 코딩 에이전트 프로젝트에 설치하는 것
│   ├── harness/
│   │   ├── METHOD.md       # 코딩 에이전트: S0~S8 방법론 본문 (뼈대)
│   │   ├── METHOD-erp.md   # ERP 어시스턴트: C0~C8 방법론 본문 (유형별로 한 바퀴씩)
│   │   ├── CRITERIA.md     # 인수 기준 15개 항목(40점) → 단계 → 만들 것 → 증명
│   │   ├── reference/      # 그대로 가져다 쓰는 규격: 평가, 기록, 계획 게이트, 보안, 메모리·개선, ERP 어시스턴트용(erp-*), 근거 자료 목록
│   │   ├── bases/          # 기반별 참고: dcode(코딩 에이전트), SAP(ERP 어시스턴트), 접속 환경에서 할 일(sap-connected)
│   │   ├── HARNESS.md      # Claude가 매 세션 따르는 작업 규칙
│   │   ├── templates/      # 단계별 산출물 양식 (결정 사항, 검증 기록, 완료 기준)
│   │   └── scripts/        # phase.sh(단계 상태·병렬 가능 여부), start-phase.sh(선행 단계 확인)
│   └── .claude/            # 단계별 스킬, SessionStart 훅
├── research/               # 조사 보고서. 문서의 근거
├── scripts/                # install.sh(설치), check.sh(고친 뒤 점검)
└── UPDATING.md             # 하네스를 고칠 때의 절차
```

## 사용법

```bash
# Claude 세팅만 (지침·규칙·설정 템플릿, 훅 예시)
bash scripts/install.sh --claude-only ~/work/my-project

# 코딩 에이전트 구축 프로젝트 (Claude 세팅 + 방법론 도구)
bash scripts/install.sh ~/work/coding-agent
```

이미 있는 파일은 덮어쓰지 않는다. 훅 예시는 설치만 되고 켜지지 않는다.

코딩 에이전트 프로젝트에서는 Claude Code를 열면 단계 상태가 보인다. `bash harness/scripts/phase.sh`로도 볼 수 있다.

## 코딩 에이전트 구축 단계 (축 ②)

```
S0 범위·기반 ─┬─► S1 시험지·채점기 ───────────┐
              └─► S2 뼈대·관측 ─────────► [기준선] ─┬─► S3 컨텍스트·메모리 ─┐
                                                   ├─► S4 도구·스킬 ───────┼─► S6 자기개선 ─┐
                                                   └─► S5 실행 제어 ───────┤                ├─► S8 배포·운영
                                                                           └─► S7 최적화 ───┘
```

- 같은 열에 있는 단계는 동시에 진행할 수 있다(S1과 S2, S3·S4·S5, S6과 S7).
- 만드는 것은 병렬, 반영하는 것은 하나씩이다. 반영할 때마다 평가를 돌린다. 읽기는 병렬, 쓰기는 한 번에 한 에이전트다.
- 평가(S1)와 기록(S2)이 먼저다. 재지 못하면 좋아졌는지 알 수 없다.
- 병렬로 만들더라도 순서를 지킬 곳이 있다(편집 형식 → 편집 검사, 도구 정의 동결 → 캐시 측정 등). `METHOD.md`의 "결합 지점" 표에 있다.

## ERP 어시스턴트 구축 단계 (축 ③)

단계 틀은 축 ②와 같다(C0 범위 → C1 평가 ∥ C2 뼈대·관측 → C3 지식 ∥ C4 도구 ∥ C5 제어·승인·감사 → C6 개선 ∥ C7 지연·비용 → C8 운영). 다른 점은 셋이다.

- 이 흐름을 유형마다 한 바퀴씩 돈다: 지식 답변형 → 조회·추출형 → 변경형. 앞 유형이 굳은 뒤에 다음 유형의 도구를 연다.
- 결과는 대화 밖(ERP의 상태, 참조 질의, 실제 소스)에서 확인하고, 권한은 ERP가 요청한 직원 본인의 권한으로 판정한다.
- 도구를 만들기 전에 ERP 공급사의 사용 조건(API 정책, 계약)이 그 구성을 허용하는지부터 확인한다.

단계별 양식과 `phase.sh` 연동은 아직 코딩 에이전트용만 있다. ERP 어시스턴트의 완료 기준은 `METHOD-erp.md` 본문에 있다.

## 접속할 수 있는 환경에서 이어서 할 일

이 저장소의 기반 문서는 실제 시스템 없이 썼다. 시스템에 닿는 환경에서는 아래를 따라 확인하고, 문서의 기대와 달랐던 점만 이 저장소로 되돌린다(`UPDATING.md`).

| 기반 | 할 일이 적힌 곳 | 내용 |
|---|---|---|
| dcode (코딩 에이전트) | `kit/harness/bases/dcode.md` 8절 | 설치, 린트, 테스트로 확인할 명령 |
| SAP (ERP 어시스턴트) | [`kit/harness/bases/sap-connected.md`](kit/harness/bases/sap-connected.md) | 서버 조사 → 담당자에게 받는 답 → 개발 시스템 읽기 → 쓰기 → 데이터 추출 → 화면 조작 → 평가 환경 순서의 확인표와, 결과를 적는 곳 |

실제 시스템에서 얻은 값(호스트 이름, 계정, 소스 원문, 업무 데이터, 계약 조건)은 이 저장소에 넣지 않는다.

## 근거

- 조사 보고서: [`research/`](research/README.md). 공식 문서와 공개 자료를 읽고 정리한 기록이다.
- 자료 목록: [`kit/harness/reference/sources.md`](kit/harness/reference/sources.md), `claude-setup/GUIDE.md` 끝의 "참고 자료".
- 기반 문서(`kit/harness/bases/`)는 소스와 공개 문서를 읽기만 한 결과다. 직접 확인할 항목은 `dcode.md` 8절과 `sap.md` 11절에 있고, SAP 쪽의 확인 순서는 `sap-connected.md`에 있다.
- 법규·계약에 관한 내용은 법률 자문이 아니다. 적용 여부는 회사의 담당자와 공급사가 확인한다.
