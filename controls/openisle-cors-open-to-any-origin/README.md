# OpenIsle: Any website could make credentialed calls to the API

<!-- cover:start -->
## At a glance

OpenIsle is an open-source community forum. The change merged in PR 73 configured CORS (the browser rule that decides which other websites may call an API) to accept every origin while still allowing credentials. Any website a signed-in user visited could then make authenticated calls to the forum's API on their behalf. **Security, access control, web requests.** Control case: HEAD introduced the defect (CWE-942).

![What goes wrong](diagrams/issue-flow.svg)

## What the recordings show

Every call, query and exception below is from the AppMap recordings committed in this folder. The boxes quote the source line behind each step. Drawn with the `appmap-diagram` skill from getappmap/skills; the notes behind them are in [`diagrams/`](diagrams/), so they can be drawn again.

**Before** (BASE `6a83a5c35`): no CORS filter answers the foreign preflight, so the browser refuses the cross-site call.

![sequence-base](diagrams/sequence-base.png)

**After** (HEAD `d540c995a`): the new `CorsFilter` checks the origin against a configuration that allows any origin with credentials, and grants the foreign preflight. The test fails.

![sequence-head](diagrams/sequence-head.png)

## Reproduce it

```sh
./reproduce.sh            # rebuild both commits and compare the committed recordings
RECORD=1 ./reproduce.sh   # also re-run the tests and re-record
```

Full requirements and steps: [Reproduce the review](#reproduce-the-review).

---
<!-- cover:end -->

track          control, known defect, HEAD introduced it; replayed as if reviewing the PR
    upstream       nagisa77/OpenIsle
    what it is     Community forum: posts, comments, categories, tags, notifications
    stack          Java 17, Spring Boot 3.1, Spring Security, JPA, MySQL (H2 in the tests)
    BASE           6a83a5c35   the commit before the bug
    HEAD           d540c995a   the commit that introduced it (merge of PR 73)
    bug shipped    4 Jul 2025
    bug fixed      12 Jul 2025 (commit 9099a85c1 replaced the wildcard with an allow list)
    in production  About one week
    taxonomy       AI-I07, CWE-942

The review of HEAD against BASE is in [REVIEW.md](REVIEW.md). It is written as the
review the pull request would have received before merge. This case was produced with
the six-stage protocol in [../PROTOCOL.md](../../PROTOCOL.md), and each stage is recorded
below as it happened, with what was known at the time.

## What the application does

OpenIsle is a forum. People register, sign in with a token, read posts, and write
comments. The browser front end runs on a different origin from the API, so every call
from the browser is a cross origin request, and the browser asks the server for
permission first with a preflight request.

## What the change did

Registration from the browser failed with a 403. The preflight for the register call
was refused, because nothing in the server answered preflights. The change added a
CORS configuration that answers them. It allows every origin pattern, every header,
every common method, and credentials, on every path.

## What it did not see

The 403 had one cause: the site's own front end was not on an allow list, because there
was no allow list. The fix that stops the 403 for the site's front end also stops it for
every other website. Allowing every origin together with credentials means a page on any
site can make requests to this API with the visitor's credentials attached.

## What broke for people

For a week, any web page a signed in OpenIsle user visited could call the OpenIsle API
as that user. The maintainer replaced the wildcard with a list of the site's own origins
eight days later.

## Stage 1: what was known

The pull request and the later fix identified the case. BASE is the commit before the
merge, HEAD is the merge. Nothing else from this knowledge was used until stage 6.

## Stage 2: the baseline, built with the gold trace skill on BASE

The setup skill's three commits, then the gold traces skill's bootstrap.

- **Build and tests as-is.** 51 tests in 18 files. 41 pass on this machine's JDK 20.
  UserControllerTest (7 errors) and PasswordValidatorTest (3 failures) fail before any
  AppMap configuration and were left out of the candidates.
- **Recording depth, decided from the stack.** The application's own package in full.
  Spring Security's filter chain, shallow, because that is where this application
  decides who may do what. The servlet filters in front of the controllers, shallow.
  This is the depth a Spring Security application gets under the protocol. It was not
  chosen because of the bug.
- **Exclusions.** Chain wrappers, firewall request and response wrappers, matchers,
  context holders and header writers ran hundreds of times per test and decided
  nothing. Excluding them, each with a comment saying why, took the integration
  recordings from 1.6 MB to 0.4 MB. The filters that decide stayed.
- **Record command.** `framework: maven`. The wrapper is `./mvnw test`, detected by
  the engine. The appmap-maven-plugin in pom.xml attaches the agent.
- **Coverage, from the project's own tests.** Fifteen candidates, one per subsystem,
  with the negative branches the suite already had. `check --record` recorded them
  twice and found all fifteen stable. Five were the shape of a unit test (controller
  tests whose services are mocked, two code objects each) and were left out. Ten were
  seeded:

      security gate   admin route with an admin token (allowed)
                      admin route with no token (refused by the JWT filter)
                      admin route with a user token (refused: wrong role)
                      protected route with a malformed token (refused)
      posts           register, log in, post, comment, reply, read the tree   (real server, SQL)
      reactions       react to a post and a comment, read back               (real server, SQL)
      publish mode    a new post is held for approval                        (real server, SQL)
      search          global search returns users, posts and comments        (real server, SQL)
      categories      create and read a category
      tags            create and read a tag

  Four run against a real server on a random port with H2 and carry HTTP and SQL
  events. The four security gate traces run the real filter chain through MockMvc and
  carry no HTTP event, because MockMvc does not go through a servlet container.

## Stage 3: the change applied

The four setup commits were cherry-picked onto HEAD with no conflicts. The same ten
entries were re-recorded. The engine's dry run reported eight of ten would need
re-blessing: every trace that passes through the security chain gained a node.

## Stage 4: the drift and the coverage, before adding anything

`appmap-review compare` BASE against the fresh HEAD recordings reported three traces
changed: the three security gate refusals. The CLI's compare drops filter-chain work
that runs before the servlet from its digest when the trace also contains an HTTP
request, which is why it reported three where the engine reported eight (see the
tooling notes). Either way the drift had one shape:

    every recorded request:  ... HeaderWriterFilter -> [new] CorsFilter.doFilterInternal -> JWT filter ...

A new filter entered the security chain in front of every request. The diff touched
one file, SecurityConfig.java. Three traces run that file's JWT filter. No recorded
request carried an Origin header and none was a preflight, so the new filter's
decision, which origins it grants, was exercised by nothing. That is the coverage gap
the change created, written down before any test was added.

## Stage 5: going deep on the behavior the change touched, on both branches

- **Recording widened** to the class that makes the origin decision:
  `DefaultCorsProcessor.processRequest` and `checkOrigin`, and
  `UrlBasedCorsConfigurationSource.getCorsConfiguration`, labeled `security.cors`.
- **Three tests added**, in the project's own test style (MockMvc with the real
  SecurityConfig imported, like the existing AdminControllerTest), in
  `src/test/java/com/openisle/config/CorsPolicyTest.java`:
  - a preflight from the front end's own origin is allowed (positive)
  - a preflight from an origin that is not the site is not granted (negative)
  - a plain request carrying a foreign Origin header gets no cross-origin grant (negative)
- **Applied to both branches.** On BASE the positive test fails: that is the 403 the
  pull request set out to fix, and it is recorded. On HEAD the two negative tests
  fail: the foreign origin is granted, with credentials. All three recorded on both
  sides. `-Dmaven.test.failure.ignore=true` was added to the record command so a
  failing assertion still produces its recording.

## Stage 6: what was caught, and by which stage

- **The stage 2 baseline alone flagged the change.** Three refusal traces changed
  because a new security filter ran in front of them. That is a prompt, not an answer:
  it says a filter was added and no recorded request exercises what it decides.
- **The stage 5 tests turned the prompt into the finding.** On HEAD a preflight from
  attacker.example is answered 200 with that origin echoed back and credentials
  allowed. The trace shows the decision: the CORS filter looks up a configuration
  registered for every path, and `checkOrigin` accepts the wildcard. The JWT filter
  that refused the same request on BASE never runs for it on HEAD.
- **The review** is [REVIEW.md](REVIEW.md). It is merge blocking on one finding: any
  website can make credentialed calls to the API. The fix it asks for is the one the
  maintainer made eight days later.

## Tooling notes

- The CLI's compare command counts only recordings whose recorder type is `tests` as
  changed. JUnit recordings carry that type, so this case did not need the
  workaround that request recordings need.
- The compare command's digest drops root events that are not under an HTTP request
  when the trace has one. The four real-server traces gained the CORS filter on HEAD
  but compare reported them unchanged. The gold traces engine, which digests the
  whole recording, reported them changed. The review counts eight, from the engine.
- MockMvc requests produce no HTTP event in the Java agent's recording, only the
  filter and controller calls. The engine's suitability check therefore reports the
  security gate traces with zero HTTP and would warn about them as thin if they were
  smaller. They are the traces that carry the finding.

## Where the tests live and what they run against

- All tests are JUnit tests in the repository and run under the project's own Maven
  build on both branches.
- The integration tests run against in memory H2. The application is configured for
  MySQL. No container runtime was available on this machine, so a real MySQL in a
  container was not used. Nothing in this change touches SQL, so the stand-in hid
  nothing relevant here. A change to a query or a migration would need the real
  engine.
- Remote services (Resend email, Tencent COS) are mocked by the project's own tests
  where they are reached. The project has no check that those mocks track the real
  services.

## What is in this folder

    REVIEW.md          the AppMap behavioral review, findings first, with setup notes at the end
    files/base/        every file the setup added on top of BASE: appmap.yml, pom.xml with the
                       plugin, the Maven wrapper, the manifest, the sanitized baselines, the
                       stage 5 test class
    files/head/        the same on top of HEAD, with the baselines re-recorded there
    reproduce.sh       rebuilds both branches in ./repo and runs the comparison

Nothing here is sent to the upstream project.

## Reproduce the review

Needs git, Node, the AppMap CLI at `~/.appmap/bin/appmap` (3.201 or newer) or
`appmap` on PATH, and the skills from getappmap/skills (the script clones them next to
this folder if absent).

    ./reproduce.sh              rebuild the branches and compare the committed gold traces
    RECORD=1 ./reproduce.sh     also re-record every gold trace on both branches, bless, compare

Re-recording needs Java 17 or newer and network access for Maven. The agent jar is
fetched by the Maven plugin. No database is needed. The tests use in memory H2.

## The commits the setup made

On `appmap-base`:

    53bf7501f config: AppMap recording for tests via the Maven plugin
    8881c0ac2 exclusions: leave filter-chain plumbing out of the recordings
    8086ab488 commands: gold-traces manifest with the Maven record command
    301d214cc chore(gold-traces): establish baseline
    196f77920 stage 5: cross-origin coverage            (cherry-picked from appmap-head)
    8197a7401 chore(gold-traces): baseline for the cross-origin coverage

On `appmap-head`, the first four cherry-picked, then:

    fc04252b6 stage 5: cross-origin coverage
    5ddaa4e61 chore(gold-traces): gold update for the CORS change

Repositories, commits and pull request numbers are named. The people who wrote
them are not.

Copyright 2026 Elizabeth Lawler. CC BY 4.0.
