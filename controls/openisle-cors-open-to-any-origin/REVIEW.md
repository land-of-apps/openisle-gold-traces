# AppMap Behavioral Review: CORS opened to every origin, with credentials, to fix a 403 on register

**Revisions:** `appmap-head` (d540c995a) vs `appmap-base` (6a83a5c35) · **Date:** 2026-09-16 ·
**Commits:** `e745d757b` Add CORS configuration (PR 73, "Fix 403 on register by enabling CORS")

> ⚠️ **How this review works.** Thirteen of the project's JUnit tests were recorded on
> both revisions with the AppMap Java agent (a gold trace: the security filters a request
> passes through, the application code it reaches, the SQL it runs). Ten come from the
> project's own suite. Three were added at stage 5 of the protocol, after the first
> comparison showed a new filter in the security chain that no recorded request
> exercised. The two sets of recordings were compared. Timing and data values are
> excluded, so every change below is a real difference in what ran. Two caveats, stated
> once. Requests made through MockMvc carry no HTTP event in the Java agent's recording,
> only the filter and controller calls. The integration tests run on in memory H2, not
> MySQL, and nothing in this change touches SQL.

## What the change does

The forum's browser front end lives on a different origin from its API. Before this
change the API did not answer the browser's preflight requests, so registering from the
browser failed with a 403. The change adds a CORS configuration and wires it into the
security filter chain ahead of the JWT filter. The configuration allows every origin
pattern, the methods GET, POST, PUT, DELETE and OPTIONS, every header, and credentials,
and it applies to every path. Nothing else changes.

## Summary

| Severity | Findings | Action required |
| --- | --- | --- |
| 🔴 High | 1 · A page on any website can make credentialed requests to this API on behalf of a signed in visitor (#1) | Replace the wildcard with the site's own origins before merge |
| 🟢 Low | 1 · The configuration is applied to every path, including ones no browser page calls (#2) | Register it for `/api/**` only |

Merge blocking. The change fixes the 403: on the head revision the preflight from the
front end's origin is answered and allowed, and the recording shows it. The same
recording set shows the preflight from `attacker.example` answered the same way, with
credentials allowed. The one action is to allow only the front end's origins, which is
one line and is what the maintainer did eight days after this merged.

## Findings

### 1 · 🔴 HIGH: A page on any website can make credentialed requests to this API as a signed in visitor

**File:** [src/main/java/com/openisle/config/SecurityConfig.java:67](src/main/java/com/openisle/config/SecurityConfig.java) (`corsConfigurationSource`) ·
**Evidence:** `CorsPolicyTest#preflightFromForeignOriginIsNotGranted` and
`CorsPolicyTest#requestWithForeignOriginGetsNoCorsHeaders` (both pass on base and fail
on head, recorded on both), with the three security gate refusals (changed: the new
filter runs in front of them)

**Background.** A browser will not let a page on one site read the answer to a request it
made to another site unless the other site says so. It asks first, with a preflight
carrying the page's origin, and the server's answer names the origin that is allowed and
whether the visitor's credentials may travel with the request. That answer is the whole
protection. `corsConfigurationSource` is where OpenIsle now writes it.

```
preflight  OPTIONS /api/hello   Origin: https://attacker.example

base:  FilterChainProxy -> HeaderWriterFilter -> LogoutFilter -> JWT filter
         no token, not an /api/auth path -> 401 written by the JWT filter, no CORS headers
         (the front end's own preflight gets the same refusal: that is the 403 the PR fixes)

head:  FilterChainProxy -> HeaderWriterFilter -> CorsFilter
         -> getCorsConfiguration("/**") -> processRequest -> checkOrigin: pattern "*" matches
         -> 200  Access-Control-Allow-Origin: https://attacker.example
                 Access-Control-Allow-Credentials: true
         the JWT filter never runs for the preflight
```

**What is right.** The front end's origin is now answered, so registering from the
browser works, and the recording of the front end preflight proves it. Answering
preflights in the security chain ahead of the JWT filter is the correct place.

**What is off.** The pattern that admits the front end is `*`, and credentials are
allowed with it. The recording on the head revision shows the preflight from
`attacker.example` granted, that origin echoed back, credentials permitted. To a person:
while signed in to OpenIsle, visiting any other website lets that website act on the
OpenIsle API as them. Spring refuses the literal combination of `allowedOrigins("*")`
with credentials for exactly this reason. The change uses `allowedOriginPatterns("*")`,
which is the form that gets past that refusal.

**Fix.** Name the front end's origins and keep credentials only for them. The two
negative tests added at stage 5 then pass on head, and they stay in the gold set as the
guard.

```java
CorsConfiguration config = new CorsConfiguration();
config.setAllowedOrigins(List.of("https://www.open-isle.com", "http://localhost:3000"));
config.setAllowedMethods(List.of("GET", "POST", "PUT", "DELETE", "OPTIONS"));
config.setAllowedHeaders(List.of("Authorization", "Content-Type"));
config.setAllowCredentials(true);
```

### 🟢 Low

- **2** · The configuration is registered for `/**`, so every path answers preflights,
  not only the API. [SecurityConfig.java:75](src/main/java/com/openisle/config/SecurityConfig.java).
  Register it for `/api/**`. Every recorded request, including ones no browser page
  makes, now passes through the filter.

## Checks performed

| Check | Result | Note |
| --- | --- | --- |
| Recorded behavior compared | ⚠️ 6 changed by compare, 11 by the engine → #1 | the new filter runs in front of every request; only the preflights' outcomes changed |
| Behavior changed in code the PR did not touch | ✅ none | every changed node is the CORS filter or its consequence |
| Places that should have the check but do not | 🔴 → #1 | the origin check exists and accepts every origin |
| Tests and recordings for the new behavior | ✅ after stage 5 · ❌ before it | the project had no cross-origin test; three were added on both revisions |
| Database queries | ✅ clean | no SQL changed |
| HTTP responses | ⚠️ → #1 | preflight refused on base, granted to a foreign origin on head |
| Intended changes confirmed by a recording | ✅ | the front end preflight is answered on head |

<details>
<summary><b>Review detail</b> — features, coverage, labels, drift</summary>

### Feature List

1. **Answer browser preflights** so the front end can register from the browser.

### Coverage Matrix

| Feature | Covered by | Status |
| --- | --- | --- |
| Answer browser preflights | `CorsPolicyTest#preflightFromFrontEndOriginIsAllowed` | ✅ added at stage 5 |
| Restrict which origins are answered | `CorsPolicyTest#preflightFromForeignOriginIsNotGranted`, `#requestWithForeignOriginGetsNoCorsHeaders` | ✅ added at stage 5, and they are the finding |
| Token required on protected routes | `AdminControllerTest#adminHelloMissingToken`, `#adminHelloNotAdmin`, `HelloControllerTest#helloInvalidToken` | ✅ unchanged outcome, filter added in front |
| Content flows (posts, reactions, publish mode, search) | four integration tests | ✅ unchanged outcome, filter added in front |

Before stage 5 the first two rows were ❌: the diff's one feature ran under no recorded
request.

### Suggested Labels

None needed. The stage 5 recording config labels the CORS decision `security.cors`.
The JWT filter in `SecurityConfig$1` carries no label and would benefit from
`security.authentication`.

### Behavioral Drift

- Three CORS traces: new on both sides in the sense that the tests were added, changed
  between sides. On base the request reaches the JWT filter and is refused there. On
  head `CorsFilter`, `getCorsConfiguration`, `processRequest` and `checkOrigin` run and
  the JWT filter does not.
- Three security gate refusals: `CorsFilter.doFilterInternal` added in front of the
  JWT filter. Outcome unchanged. Intended propagation.
- Four integration traces and one admin allowed trace: the same filter added. Outcome
  unchanged. Reported changed by the engine, unchanged by the CLI compare (see notes).

</details>

<details>
<summary><b>Setup notes</b></summary>

**Recorder.** AppMap Java agent via appmap-maven-plugin 1.3.0 (prepare-agent), JUnit
recordings, one per test. Record command `./mvnw test -Dtest=...` built by the engine
from `framework: maven`, with `-Dmaven.test.failure.ignore=true` so a failing assertion
still yields its recording.

**appmap.yml.** `com.openisle` in full. `org.springframework.security.web` shallow with
the chain wrappers, firewall, matchers, context holders and header writers excluded,
each with a reason. `org.springframework.web.filter` shallow with the plumbing filters
excluded. At stage 5, `org.springframework.web.cors` by method (`processRequest`,
`checkOrigin`, `getCorsConfiguration`) labeled `security.cors`.

**Deviation: JDK.** JDK 20 on this machine. Ten of the project's 51 tests fail before
any AppMap configuration (UserControllerTest, PasswordValidatorTest) and were not
candidates.

**Deviation: database.** In memory H2 through the project's own test properties. No
container runtime was available. The change touches no SQL.

**Deviation: compare digest.** The CLI's compare drops filter-chain events before the
servlet from a trace's digest when the trace has an HTTP request. Five traces the
engine reported changed were reported unchanged by compare. The review counts the
engine's result.

**Invocation record.**

    node $SKILL/appmap-gold-traces/assets/manage.mjs check  --dir gold_traces --record
    node $SKILL/appmap-gold-traces/assets/manage.mjs update --dir gold_traces --record
    node $SKILL/appmap-review/assets/review.mjs compare --base appmap-base --head appmap-head
    Run in: the repository root of the OpenIsle clone, on each branch in turn.

</details>

Repositories, commits and pull request numbers are named. The people who wrote them are not.

Copyright 2026 Elizabeth Lawler. CC BY 4.0.
