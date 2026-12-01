# AGENTS.md - Project Rules & Development Harness

## Project Overview
"Yazılım Mühendisliği için Yenilik Algoritması" (Innovation Algorithm for Software Engineering)
A Ruby 3.4 CLI application integrating GenAI System 1 Decision Models (TypeSafe Jev / Decision API) with Genrich Altshuller's TRIZ contradiction matrix for software engineering.

## Rules & Disciplines
1. **Ruby Version**: Ruby 3.4 (`.ruby-version`).
2. **Standard Library Only**: No external gems required (`net/http`, `uri`, `json`, `minitest`).
3. **Secret Hygiene**: API keys are NEVER hardcoded. Read strictly via `ENV.fetch('JEV_API_KEY', nil)`, `ENV.fetch('DECISION_API_KEY', nil)`, or `ENV.fetch('GEMINI_API_KEY', nil)`.
4. **Defensive Coding**:
   - Safe navigation: `dig`, `fetch`, `&.` to prevent silent nil errors.
   - String vs Symbol key separation maintained consistently.
   - Enumerable idioms: `sort_by`, `max_by`, `select`, `find`, `transform_values`.
   - FORBIDDEN: Monkey patching and `method_missing`.
5. **System 1 vs System 2 Benchmark**:
   - System 1 (Decision Model): ~100–250 ms reflex decisions, calibrated probability distribution across discrete candidates.
   - System 2 (Generative LLM): ~5,000–11,000 ms text generation.
   - Fail-closed defense: `other/none` fallback when candidates do not resolve confidence thresholds.
6. **Testing**:
   - Network-free unit tests under `test/` using Minitest.
   - All tests must pass cleanly without network access or API keys.

## Commands
- Run CLI Application:
  ```bash
  ruby yenilik.rb
  ```
- Run Unit Tests:
  ```bash
  ruby -Ilib -Itest test/test_all.rb
  ```
  Or individually:
  ```bash
  ruby -Ilib -Itest test/test_triz_matrix.rb
  ruby -Ilib -Itest test/test_decision_client.rb
  ruby -Ilib -Itest test/test_scorecard.rb
  ruby -Ilib -Itest test/test_cli_runner.rb
  ```
