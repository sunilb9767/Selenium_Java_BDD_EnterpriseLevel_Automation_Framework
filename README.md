# Selenium Java BDD Enterprise-Level Automation Framework

A Java-based browser automation framework for [Expand Testing](https://practice.expandtesting.com), using **Selenium WebDriver**, **Cucumber BDD**, **TestNG**, **Maven**, and the **Page Object Model (POM)**. It supports local and remote execution, parallel cross-browser tests on Selenium Grid, failure screenshots, Extent HTML/PDF reports, automatic and manual failed-scenario reruns, Jenkins pipelines, and lightweight GitHub Actions pull-request validation.

> **CI distinction:** GitHub Actions checks that the Maven project compiles; **Jenkins executes the Selenium browser tests**. A successful GitHub Actions check does not mean UI tests have run.

## Features

- Readable Gherkin feature files with Cucumber and reusable Page Objects.
- TestNG suites for single-browser, parallel cross-browser, and failed-scenario reruns.
- Chrome, Firefox, and Edge through Docker-based Selenium Grid; local browser execution is also supported.
- Cucumber tag-expression filtering (`@smoke`, `@regression`, `@TC-DYNTABLE-001`, etc.).
- Thread-aware driver/browser management, explicit waits, and failure screenshots.
- Extent Spark HTML, Extent PDF, Cucumber, and TestNG/Surefire reporting.
- Browser-wise HTML test execution summary for cross-browser Jenkins runs.
- Automatic retry **once**, for failed scenarios in **single-browser** Jenkins runs; manual rerun from a prior build's archived failure list.
- Jenkins parameterized Windows pipeline, secured QA configuration, archived reports, email notifications, timeout, concurrency protection, and build retention.
- GitHub Actions Maven compilation check on pull requests to `main`.

## Technology stack

| Area | Technology |
| --- | --- |
| Language / compatibility | Java source target 17; JDK 21 used in Jenkins and PR CI |
| Automation | Selenium WebDriver 4.39.0 |
| BDD | Cucumber 7.25.0 |
| Runner | TestNG 7.12.0, Maven Surefire |
| Build | Maven 3.9.x |
| Design | Page Object Model, dependency injection via PicoContainer |
| Logging | Log4j 2 with SLF4J 2 bridge |
| Reports | Extent Spark HTML, Extent PDF, Cucumber HTML/JSON, TestNG XML |
| Grid | Docker Compose; Selenium Grid 4.39.0 with Chrome, Firefox, Edge |
| CI | Windows Jenkins Pipeline; GitHub Actions PR compile validation |

## Repository layout

```text
.
├── .github/workflows/pr-validation.yml   # Maven compile verification on PRs
├── Jenkinsfile                            # Windows Jenkins pipeline
├── docker-compose.yml                     # Selenium hub + 3 browser nodes
├── scripts/Generate-BrowserSummary.ps1    # Cross-browser report generator
├── pom.xml
├── testng.xml                             # Single-browser suite
├── testng-crossbrowser.xml                # Parallel Chrome/Firefox/Edge suite
├── testng-rerun.xml                       # Previously failed scenarios
├── src/
│   ├── main/
│   │   ├── java/
│   │   │   ├── base/                    # Common page interactions
│   │   │   ├── config/                  # Configuration loading
│   │   │   ├── constants/
│   │   │   ├── driver/                  # Browser context and driver lifecycle
│   │   │   ├── pages/                   # Page Objects
│   │   │   └── utils/
│   │   └── resources/
│   │       ├── config/config.properties
│   │       ├── environments/            # qa/staging/prod templates
│   │       └── log4j2.xml
│   └── test/
│       ├── java/{hooks,runners,stepdefs}/
│       └── resources/
│           ├── features/                # Gherkin scenarios
│           ├── extent.properties
│           └── pdf-config.yaml
└── README.md
```

Generated `target/` reports, browser screenshots, logs, and real environment property files must not be committed.

## Prerequisites

For local execution:

1. JDK **21** (recommended, matching CI; compiled bytecode targets Java 17), with `java -version` working.
2. Maven **3.9.x**, with `mvn -version` working.
3. Git and optionally Eclipse/IntelliJ.
4. For local mode: the relevant installed browser. For remote mode: Docker Desktop with Linux containers and Docker Compose.

For Jenkins execution, the Windows build machine also needs JDK 21, Maven 3.9.x, Git, Jenkins, and a reachable Selenium Grid. This repository does **not** rely on a Maven Wrapper executable; use `mvn` unless one is added later.

## Clone and configure

```bash
git clone https://github.com/sunilb9767/Selenium_Java_BDD_EnterpriseLevel_Automation_Framework.git
cd Selenium_Java_BDD_EnterpriseLevel_Automation_Framework
```

The project loads `src/main/resources/config/config.properties` first, then loads the environment-specific properties file selected by the `env` property (normally `qa`). For local use, create the required files from the checked-in templates and supply your own valid test credentials:

```bash
cp src/main/resources/environments/qa.properties.example src/main/resources/environments/qa.properties
```

The environment-specific file may contain application credentials or URLs; **never commit it**. The `.gitignore` excludes real `qa.properties`, `staging.properties`, and `prod.properties` files. Similar templates are available for staging and production. Prefer a disposable practice/test account and do not use real production secrets.

In Jenkins, `ConfigReader` first checks the `ENV_CONFIG_FILE` environment variable for a secure file path, then falls back to `src/main/resources/environments/<env>.properties` for local development. Jenkins supplies this path using its **Secret file** credential `qa-automation-properties`.

Compile without running browser tests:

```bash
mvn -B -ntp -DskipTests clean verify
```

## Start Selenium Grid

From the repository root, with Docker Desktop running:

```bash
docker compose up -d
docker compose ps
```

Open the Grid dashboard at <http://localhost:4444/ui/> and confirm that **Chrome, Firefox, and Edge** nodes are available. The Compose configuration binds the Grid hub to the local machine. When finished:

```bash
docker compose down
```

> Remote browser tests require the Grid to remain running for the entire execution.

## Run tests with Maven

Commands below are for the repository root. The framework reads `-D` system properties before values in its properties files. The default environment is `qa` when configured that way in `config.properties`.

**Single browser — remote Chrome, passing smoke example:**

```bash
mvn -B clean test \
  "-DtestngSuiteFile=testng.xml" \
  "-Dbrowser=chrome" \
  "-DexecutionMode=remote" \
  "-DgridUrl=http://127.0.0.1:4444" \
  "-Dheadless=true" \
  "-Dcucumber.filter.tags=@TC-DYNTABLE-001" \
  "-Denv=qa"
```

**Single browser — local Chrome:**

```bash
mvn -B clean test \
  "-DtestngSuiteFile=testng.xml" \
  "-Dbrowser=chrome" \
  "-DexecutionMode=local" \
  "-Dheadless=false" \
  "-Dcucumber.filter.tags=@TC-DYNTABLE-001" \
  "-Denv=qa"
```

**Parallel cross-browser — Chrome, Firefox, Edge on Grid:**

```bash
mvn -B clean test \
  "-DtestngSuiteFile=testng-crossbrowser.xml" \
  "-DexecutionMode=remote" \
  "-DgridUrl=http://127.0.0.1:4444" \
  "-Dheadless=true" \
  "-DdataProviderThreadCount=1" \
  "-Dcucumber.filter.tags=@TC-DYNTABLE-001" \
  "-Denv=qa"
```

In cross-browser mode, the TestNG suite chooses the browsers; **do not** override all of them with `-Dbrowser=chrome`.

**Useful tag examples:**

```text
@smoke
@regression
@TC-DYNTABLE-001
@smoke and not @negative
```

**Rerun failed examples locally** (after a failed initial run has created `target/rerun.txt`):

```bash
mvn -B test -Prerun \
  "-DtestngSuiteFile=testng-rerun.xml" \
  "-Dbrowser=chrome" \
  "-DexecutionMode=remote" \
  "-DgridUrl=http://127.0.0.1:4444" \
  "-Dheadless=true" \
  "-Denv=qa"
```

**Do not run `mvn clean` before rerun**: it deletes `target/rerun.txt`, which identifies the failed example(s).

## Jenkins pipeline (Windows)

Create a **Pipeline** job with **Pipeline script from SCM** → **Git**, set the repository URL above, choose the branch to build (currently `*/feature/jenkins-windows-ci` while PR #6 is open), and use `Jenkinsfile` as the script path.

Configure these tool names in **Manage Jenkins → Tools**:

- JDK: `JDK-21`
- Maven: `Maven-3.9`
- Git: `Default` (installed executable, e.g. `C:\Program Files\Git\cmd\git.exe`)

Required Jenkins setup:

- A **Secret file** credential with ID `qa-automation-properties`, containing the relevant QA environment configuration.
- An available Selenium Grid at `http://127.0.0.1:4444` for remote execution.
- Pipeline/SCM, Copy Artifact, HTML Publisher, JUnit, and Extended Email support used by the `Jenkinsfile`.
- Email configuration (SMTP credentials and recipients) maintained in Jenkins, **not** in Git.

### Build parameters

| Parameter | Purpose |
| --- | --- |
| `EXECUTION_ACTION` | `run-new-tests` or `manual-rerun` |
| `RUN_TYPE` | `single-browser` or `cross-browser` |
| `BROWSER` | `chrome`, `firefox`, or `edge` for single-browser mode |
| `EXECUTION_MODE` | `remote` (Grid) or `local` |
| `TAGS` | Cucumber tag expression (new test runs) |
| `HEADLESS` | Run browser headlessly or visibly |
| `AUTO_RERUN_FAILED` | Retry failed examples once in new **single-browser** runs |
| `FAILED_BUILD_NUMBER` | Earlier build number, required for `manual-rerun` |

### Jenkins execution examples

**Passing smoke run:** `EXECUTION_ACTION=run-new-tests`, `RUN_TYPE=cross-browser`, `EXECUTION_MODE=remote`, `TAGS=@TC-DYNTABLE-001`, `HEADLESS=true`, `AUTO_RERUN_FAILED=false`.

**Automatic retry demonstration:** `EXECUTION_ACTION=run-new-tests`, `RUN_TYPE=single-browser`, `BROWSER=chrome`, `TAGS=@TC-LOGIN-002`, `AUTO_RERUN_FAILED=true`. The deliberately failing example is retried once; the build appropriately remains `FAILURE` if that failure persists.

**Manual rerun:** `EXECUTION_ACTION=manual-rerun`, `RUN_TYPE=single-browser`, `BROWSER=chrome`, and `FAILED_BUILD_NUMBER=<earlier failed build>`. Jenkins retrieves the archived failure list and executes those examples, regardless of the `TAGS` field shown in the job form or email.

The pipeline prevents concurrent builds, has a 60-minute timeout, retains the most recent 30 build records, and archives available reports and screenshots. Automatic rerun is intentionally **not supported for cross-browser runs**, preventing mixed browser failure lists.

### Reports and archived artifacts

For a local Maven run, reporting generally appears at:

```text
target/cucumber-reports/
target/surefire-reports/
target/extent-reports/SparkReport/Spark.html
target/extent-reports/PdfReport/ExtentReport.pdf
target/extent-reports/screenshots/
target/rerun.txt                    # created when examples fail
```

Jenkins preserves separate evidence by execution phase:

```text
target/ci-results/initial/
target/ci-results/rerun/             # only when an automatic retry ran
target/ci-results/manual/            # only for manual-rerun builds
target/ci-results/initial/browser-summary/index.html  # cross-browser only
```

The browser summary is generated by `scripts/Generate-BrowserSummary.ps1` from TestNG XML. Initial, automatic-rerun, and manual-rerun HTML reports are published only when their respective files exist. An email notification is sent for each completed pipeline execution according to Jenkins email configuration; a successful build immediately after a failed build may be labeled `RECOVERED`.

### Scheduling

**Scheduled execution is optional and is not part of the final validation checklist for this project.** Jenkins may still have a **Build periodically** trigger configured in the job UI. **Skipping its validation does not disable the trigger.** If unattended runs are not wanted, go to **Job → Configure → Build Triggers** and uncheck **Build periodically**, then save.

A local Jenkins/Windows setup requires the machine to be awake and the Grid service running during any scheduled run.

## GitHub Actions and pull requests

The workflow at `.github/workflows/pr-validation.yml` runs for pull requests targeting `main`. It uses a GitHub-hosted Windows runner, Java 21, and Maven:

```bash
mvn -B -ntp -DskipTests clean verify
```

This compiles application and test sources **without running Selenium tests**. Therefore, test failures, Grid connectivity, and reporting need separate Jenkins validation.

The `main` branch is protected with a pull request requirement and the `Maven Compile Validation` required status check. It also requires the PR branch to be up to date. Repository administrator bypass is not currently enforced. Draft PR [#6](https://github.com/sunilb9767/Selenium_Java_BDD_EnterpriseLevel_Automation_Framework/pull/6) contains the Jenkins CI integration and should be reviewed before merging.

## Validation evidence (29 November 2026)

| Jenkins build | Coverage | Observed result |
| --- | --- | --- |
| `#37` | Chrome remote dynamic table; dependency changes | 1 passed; reports and success email verified |
| `#38` | Chrome remote dynamic table; TestNG DTD change | 1 passed; TestNG warning removed |
| `#39` | Parallel Chrome + Firefox + Edge dynamic table | 3 passed, 0 failed; browser summary generated |
| `#40` | Login scenario outline with automatic retry | Initial 3 passed / 1 intentionally failed; only failing example retried; expected `FAILURE` |
| `#41` | Manual retry of failed example from build #40 | One failure retrieved and rerun; expected `FAILURE` and email received |

The login case `@TC-LOGIN-002` includes an **intentionally retained assertion mismatch** (expected username error, actual password error) to validate screenshot capture, retry behavior, error reporting, and failure notifications. Do not treat that intentional result as a framework infrastructure failure. Avoid using that case as a required passing CI check until the test expectation is intentionally revised.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Selenium Grid is unavailable | Start Docker Desktop; run `docker compose up -d`; inspect <http://localhost:4444/ui/> |
| Browser session cannot be created | Check Grid node readiness, requested browser, Grid URL, and Docker container logs |
| Environment file cannot be loaded | Check local `qa.properties` template setup or Jenkins Secret file credential `qa-automation-properties` |
| GitHub Actions passes but Selenium tests fail | The PR workflow compiles only; inspect Jenkins browser execution and reports |
| Automatic rerun does not start | It applies only to new, failed **single-browser** executions with `AUTO_RERUN_FAILED=true` and a nonempty `target/rerun.txt` |
| Manual rerun cannot load failures | Confirm `FAILED_BUILD_NUMBER` references a previous build that archived a failure list |
| Expected login failure causes red Jenkins build | This is intentional for the identified `@TC-LOGIN-002` example |
| `Selected Git installation does not exist. Using Default` | Jenkins may fall back to a functioning Git executable; verify Git installation names and the checkout result |
| `[Checks API] No suitable checks publisher found` | Nonblocking in the current Jenkins setup; GitHub Actions PR checks are independent |
| Eclipse highlights TestNG DTD | Check Eclipse XML external-resource validation settings; verify actual behavior using a Maven/Jenkins test run |

## Security and contribution notes

- Keep credentials, SMTP keys, real environment properties, and tokens out of version control and console logs.
- Prefer small feature branches and pull requests; do not push changes directly to protected `main`.
- Before merging, verify `git status`, GitHub PR checks, and relevant Selenium/Jenkins runs.
- After merging Jenkins changes to `main`, change the Jenkins job's SCM branch from the feature branch to `*/main` **before deleting the old feature branch**, then run a smoke build against `main`.
- Existing Jenkins and GitHub Actions execution does not automatically provide cloud-hosted Selenium testing; Jenkins is currently hosted on a local Windows machine.

## Maintainer

**Sunil B** — [GitHub: @sunilb9767](https://github.com/sunilb9767)
