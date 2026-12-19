# Specification Quality Checklist: Lean Test Suite

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-12-19
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Notes

- The "user" is the maintainer and the AI agents that implement features, so the spec names test tiers and test areas. It does not name frameworks or tools.
- SC-005 (full tier at least 50% faster) depends on the baseline durations recorded under FR-017 before any pruning.
- The numeric targets were clarified with the user on 2026-12-19: 60% fewer test cases (at most 270), at most 10 app launches, a fast tier under 60 s with a warm build, and a coverage drop of at most 10 points.

## Final gate results (T066)

- Tests: 253 against 682 before, 62.9% fewer (target at most 270, 60% fewer). SC-001 ticked.
- Shared-logic test lines: 5688 against 8142 before, 30.15% fewer (target at least 30%). SC-002 ticked.
- App launches by UI tests: 9 (target at most 10). SC-003 ticked.
- Fast tier: 14 s median with a warm build (target under 60 s). SC-004 ticked.
- Full tier: 633 s, 613 s and 604 s against 1195 s before (target at most 597.5 s, which is 50% less). SC-005 not ticked: the target is not met. The baseline run also failed with a 204 s timeout, so it is not a like-for-like comparison (see baseline.md).
- Coverage drop: line 0.11 points, region 0.25 points (target at most 10 points). SC-008 ticked.
- Injected faults caught: 10 of 10. SC-007 ticked.
- Fast tier three consecutive runs: all pass. Full tier three consecutive runs: all pass. The opt-in performance test was run once by design, so SC-009 is not ticked: it requires three runs of every tier.
- SC-006 (full tier only at the final gate) is a process rule, not measured by baseline.md, so it is not ticked.
- Production behavior: no change to SvotaoKit/Sources; the only app change is UI-test support under `-uiTesting`. SC-010 ticked.
- Targeted runs documented in docs/testing-policy.md and referenced from CLAUDE.md. SC-011 ticked.
