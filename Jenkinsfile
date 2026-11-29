// Purpose: Build and run the Selenium + Cucumber + TestNG framework using Jenkins on Windows.
// Prerequisite: Jenkins must have tools named JDK-21 and Maven-3.9 configured.
// Prerequisite: Jenkins must have the secret-file credential qa-automation-properties.
// Prerequisite: ConfigReader must support the ENV_CONFIG_FILE environment variable.
// Prerequisite: Selenium Grid must be available at GRID_URL for remote execution.
// Security: Run this pipeline only on a trusted Windows Jenkins agent.

// Declare a Jenkins Declarative Pipeline, which defines the entire CI execution workflow.
pipeline {
    // Allow Jenkins to select an available agent; use a dedicated agent for production CI later.
    agent any

    // Select the preconfigured Java and Maven tools used by every build stage.
    tools {
        jdk 'JDK-21'          // Use the Jenkins installation named JDK-21 to compile and run Java tests.
        maven 'Maven-3.9'     // Use the Jenkins installation named Maven-3.9 to build the project.
    }

    // Display these inputs on Jenkins > Build with Parameters for each manual run.
    parameters {
        // Choose a fresh Cucumber run or a manual rerun of failures from an earlier build.
        choice(name: 'EXECUTION_ACTION', choices: ['run-new-tests', 'manual-rerun'],
               description: 'Start new tests or rerun failed scenarios archived by an earlier build')

        // Enable a single automatic retry only when a new single-browser run fails.
        booleanParam(name: 'AUTO_RERUN_FAILED', defaultValue: true,
                     description: 'Automatically rerun failures once (new single-browser runs only)')

        // Identify the earlier build whose archived rerun.txt supplies the manual retry list.
        string(name: 'FAILED_BUILD_NUMBER', defaultValue: '',
               description: 'Required for manual-rerun; must identify an earlier single-browser build')

        // Choose whether to execute one browser or all three browsers through Selenium Grid.
        choice(name: 'RUN_TYPE', choices: ['single-browser', 'cross-browser'],
               description: 'Single browser or Chrome + Firefox + Edge')

        // Choose the browser used when RUN_TYPE is single-browser; ignored for cross-browser runs.
        choice(name: 'BROWSER', choices: ['chrome', 'firefox', 'edge'],
               description: 'Used for single-browser runs only')

        // Choose Grid-based remote execution or a browser installed on the Jenkins agent.
        choice(name: 'EXECUTION_MODE', choices: ['remote', 'local'],
               description: 'Remote uses Selenium Grid; local uses a browser on the agent')

        // Accept any Cucumber tag expression, such as @smoke or @TC-DYNTABLE-001.
        string(
            name: 'TAGS',                                // Store the user-entered filter in the TAGS parameter.
            defaultValue: '@smoke',                      // Run smoke-tagged scenarios unless the user changes this value.
            description: 'Enter any Cucumber tag expression' // Explain the accepted input in Jenkins.
        )

        // Decide whether browsers launch headlessly without displaying a window.
        booleanParam(name: 'HEADLESS', defaultValue: true,
                     description: 'Run browser without a visible window')
    }

    // Define values available to all stages as environment variables.
    environment {
        GRID_URL = 'http://127.0.0.1:4444' // Address of the Selenium Grid running on this Jenkins machine.
    }

    // Configure build logging, safety limits, retention, and source checkout behavior.
    options {
        timestamps()                             // Add a timestamp to each line of the Jenkins console log.
        disableConcurrentBuilds()                // Prevent two builds of this job from sharing the workspace at once.
        buildDiscarder(logRotator(numToKeepStr: '30')) // Keep only the 30 most recent build records.
        timeout(time: 60, unit: 'MINUTES')         // Stop a build that takes longer than 60 minutes.
        skipDefaultCheckout(true)                // Disable automatic checkout because the next stage performs it explicitly.
    }

    // Define the stages Jenkins will execute in order.
    stages {
        // Fetch the source code and Jenkinsfile-defined project contents from the configured Git branch.
        stage('Checkout GitHub') {
            steps {
                checkout scm                      // Check out the exact Git revision selected for this build.
            }
        }

        // Confirm that the Jenkins agent can run the required Java and Maven installations.
        stage('Verify Java and Maven') {
            steps {
                // Execute Windows Command Prompt commands and display the installed tool versions.
                bat '''@echo off
REM Print the active Java runtime version to confirm the selected JDK.
java -version
REM Print the active Maven version, Java runtime, and Maven home.
mvn -version
'''
            }
        }

        // Remove results from prior builds so skipped or failed builds cannot publish stale test artifacts.
        stage('Clear Previous Test Results') {
            steps {
                bat 'if exist target rmdir /s /q target' // Delete only the generated target folder if it exists.
            }
        }

        // Ensure Selenium Grid is online before trying to run tests in remote mode.
        stage('Check Selenium Grid') {
            when {
                expression { params.EXECUTION_MODE == 'remote' } // Skip this check for local-browser execution.
            }
            steps {
                // Run a PowerShell health check against the Grid status API.
                powershell '''
# Stop this stage when a PowerShell command produces an error.
$ErrorActionPreference = 'Stop'
# Request Selenium Grid status, using the shared GRID_URL and a 15-second timeout.
$status = Invoke-RestMethod -Uri "$env:GRID_URL/status" -TimeoutSec 15
# Fail the build early when Selenium Grid is reachable but reports it is not ready.
if (-not $status.value.ready) {
    throw 'Selenium Grid is not ready. Start Grid before the build.'
}
# Confirm in the Jenkins console that Selenium Grid is ready for test sessions.
Write-Output 'Selenium Grid is ready.'
'''
            }
        }

        // Restore the failed-scenario list from an earlier build when manually retrying failures.
        stage('Retrieve Failed Scenarios For Manual Rerun') {
            when {
                expression { params.EXECUTION_ACTION == 'manual-rerun' }
            }
            steps {
                script {
                    // Manual mode reruns a single-browser failure list; cross-browser attribution is separate work.
                    if (params.RUN_TYPE != 'single-browser') {
                        error('Manual rerun currently supports RUN_TYPE=single-browser only.')
                    }
                    // Only allow a positive integer, not an arbitrary build selector or file path.
                    String sourceBuild = params.FAILED_BUILD_NUMBER.trim()
                    if (!(sourceBuild ==~ /^[1-9][0-9]*$/)) {
                        error('Enter a positive numeric FAILED_BUILD_NUMBER, e.g. 20.')
                    }
                    // Check source-build ordering in PowerShell to avoid Jenkins Groovy sandbox restrictions.
                    powershell '''
# Stop manual rerun if the selected build is not older than the current build.
$ErrorActionPreference = 'Stop'
$sourceBuildNumber = [long]::Parse($env:FAILED_BUILD_NUMBER.Trim())
$currentBuildNumber = [long]::Parse($env:BUILD_NUMBER)
if ($sourceBuildNumber -ge $currentBuildNumber) {
    throw 'FAILED_BUILD_NUMBER must be earlier than the current Jenkins build.'
}
'''
                    // Copy the exact archived rerun list from the selected build of this Jenkins job.
                    // Requires the Jenkins Copy Artifact plugin and an archived initial rerun.txt.
                    copyArtifacts(
                        projectName: env.JOB_NAME,
                        selector: specific(sourceBuild),
                        filter: 'target/ci-results/initial/rerun.txt',
                        target: '.',
                        optional: false,
                        fingerprintArtifacts: true
                    )
                    // Restore the list to the location consumed by RerunRunner.java.
                    powershell '''
# Fail when the selected build did not archive a valid failed-scenario list.
$ErrorActionPreference = 'Stop'
$source = 'target/ci-results/initial/rerun.txt'
if (-not (Test-Path $source) -or -not (Get-Content $source -Raw).Trim()) {
    throw 'The source build has no archived failed scenarios; choose a newer failed build.'
}
# Put Cucumber's source list at the standard path without altering its contents.
Copy-Item $source 'target/rerun.txt' -Force
'''
                    echo "Loaded failed scenarios from Jenkins build #${sourceBuild}."
                }
            }
        }

        // Execute the selected suite and capture the Maven exit code instead of stopping on test failures.
        stage('Run Selenium Tests') {
            when {
                expression { params.EXECUTION_ACTION == 'run-new-tests' }
            }
            steps {
                // Give ConfigReader access to the QA credentials file during test execution only.
                withCredentials([file(credentialsId: 'qa-automation-properties',
                                      variable: 'ENV_CONFIG_FILE')]) {
                    script {
                        // Keep this code available to later stages to decide whether to retry.
                        int testExitCode
                        if (params.RUN_TYPE == 'cross-browser') {
                            // Cross-browser execution requires a running Selenium Grid.
                            if (params.EXECUTION_MODE != 'remote') {
                                error('Cross-browser runs require EXECUTION_MODE=remote.')
                            }
                            // Run all configured browsers and pass the selected Cucumber tag expression.
                            testExitCode = bat(returnStatus: true, script: '''@echo off
REM Run the three-browser TestNG suite; return the exit code to Jenkins even if tests fail.
mvn -B clean test "-DtestngSuiteFile=testng-crossbrowser.xml" "-DexecutionMode=remote" "-DgridUrl=%GRID_URL%" "-Dheadless=%HEADLESS%" "-Dcucumber.filter.tags=%TAGS%" "-DdataProviderThreadCount=1" "-Dparallel=tests" "-DthreadCount=3" "-Drunner.count=3" "-Denv=qa"
''')
                        } else {
                            // Run only the selected browser with the selected Cucumber tag expression.
                            testExitCode = bat(returnStatus: true, script: '''@echo off
REM Run the single-browser TestNG suite; return its exit code without aborting report collection.
mvn -B clean test "-DtestngSuiteFile=testng.xml" "-Dbrowser=%BROWSER%" "-DexecutionMode=%EXECUTION_MODE%" "-DgridUrl=%GRID_URL%" "-Dheadless=%HEADLESS%" "-Dcucumber.filter.tags=%TAGS%" "-DdataProviderThreadCount=1" "-Denv=qa"
''')
                        }
                        // Persist the exit code so retry and result-evaluation stages can read it.
                        env.MAIN_RUN_EXIT_CODE = testExitCode.toString()
                        echo "Initial Maven test exit code: ${env.MAIN_RUN_EXIT_CODE}"
                    }
                }
            }
        }

        // Preserve the original reports before rerun Maven overwrites standard output locations.
        stage('Preserve Initial Test Reports') {
            when {
                // Do not attempt copies when tests never ran (e.g. Selenium Grid unavailable).
                expression { params.EXECUTION_ACTION == 'run-new-tests' && env.MAIN_RUN_EXIT_CODE != null }
            }
            steps {
                powershell '''
# Abort report preservation if a PowerShell file operation fails.
$ErrorActionPreference = 'Stop'
# Put original outputs in a separate folder so rerun results cannot overwrite them.
$destination = 'target/ci-results/initial'
New-Item -ItemType Directory -Path $destination -Force | Out-Null
# Copy Surefire XML results for the initial Jenkins JUnit report.
if (Test-Path 'target/surefire-reports') {
    Copy-Item 'target/surefire-reports' "$destination/surefire-reports" -Recurse -Force
}
# Copy the full Extent tree to keep PDF, HTML, and screenshot relative paths together.
if (Test-Path 'target/extent-reports') {
    Copy-Item 'target/extent-reports' "$destination/extent-reports" -Recurse -Force
}
# Preserve the original Cucumber reports for diagnostics.
if (Test-Path 'target/cucumber-reports') {
    Copy-Item 'target/cucumber-reports' "$destination/cucumber-reports" -Recurse -Force
}
# Preserve the file listing failed scenarios as evidence for the rerun.
if (Test-Path 'target/rerun.txt') {
    Copy-Item 'target/rerun.txt' "$destination/rerun.txt" -Force
}
'''
            }
        }

        // Automatically retry failed Cucumber examples once when enabled for single-browser runs.
        stage('Rerun Failed Scenarios') {
            when {
                // Do not mix Chrome, Firefox, and Edge failures in the same rerun file.
                expression { params.EXECUTION_ACTION == 'run-new-tests' && params.AUTO_RERUN_FAILED && params.RUN_TYPE == 'single-browser' && env.MAIN_RUN_EXIT_CODE != null && env.MAIN_RUN_EXIT_CODE != '0' }
            }
            steps {
                // Use the same secured configuration file as the initial test run.
                withCredentials([file(credentialsId: 'qa-automation-properties',
                                      variable: 'ENV_CONFIG_FILE')]) {
                    script {
                        // Detect whether Cucumber created a non-empty rerun file.
                        String failures = fileExists('target/rerun.txt') ? readFile('target/rerun.txt').trim() : ''
                        if (failures) {
                            echo 'Cucumber rerun file is present; rerunning failed scenarios one time.'
                            // Clear only live output folders AFTER the initial outputs have been copied.
                            powershell '''
# Prevent rerun XML and Extent output from mixing with the initial test reports.
$ErrorActionPreference = 'Stop'
foreach ($path in @('target/surefire-reports', 'target/extent-reports')) {
    if (Test-Path $path) { Remove-Item $path -Recurse -Force }
}
'''
                            // Do not use 'clean': target/rerun.txt is needed by RerunRunner.
                            int retryExitCode = bat(returnStatus: true, script: '''@echo off
REM RerunRunner reads target/rerun.txt and executes only failed examples on the chosen browser.
mvn -B test -Prerun "-DtestngSuiteFile=testng-rerun.xml" "-Dbrowser=%BROWSER%" "-DexecutionMode=%EXECUTION_MODE%" "-DgridUrl=%GRID_URL%" "-Dheadless=%HEADLESS%" "-DdataProviderThreadCount=1" "-Denv=qa"
''')
                            // Persist the retry outcome to classify recovered versus persistent failures.
                            env.RERUN_EXIT_CODE = retryExitCode.toString()
                            echo "Rerun Maven exit code: ${env.RERUN_EXIT_CODE}"
                            // Copy the retry reports into their own artifact location.
                            powershell '''
# Preserve retry results separately from the initial run.
$ErrorActionPreference = 'Stop'
$destination = 'target/ci-results/rerun'
New-Item -ItemType Directory -Path $destination -Force | Out-Null
# Copy the retry's new Surefire XML files for Jenkins JUnit reporting.
if (Test-Path 'target/surefire-reports') {
    Copy-Item 'target/surefire-reports' "$destination/surefire-reports" -Recurse -Force
}
# Copy retry HTML/PDF/screenshots as a complete Extent report tree.
if (Test-Path 'target/extent-reports') {
    Copy-Item 'target/extent-reports' "$destination/extent-reports" -Recurse -Force
}
# Copy the rerun-specific Cucumber JSON and HTML files if generated.
if (Test-Path 'target/cucumber-reports/rerun.json') {
    Copy-Item 'target/cucumber-reports/rerun.json' "$destination/rerun.json" -Force
}
if (Test-Path 'target/cucumber-reports/rerun.html') {
    Copy-Item 'target/cucumber-reports/rerun.html' "$destination/rerun.html" -Force
}
'''
                        } else {
                            // A failed Maven command without a rerun list cannot be safely retried.
                            env.RERUN_EXIT_CODE = 'NOT_RUN'
                            echo 'No failed-scenario entries in target/rerun.txt; retry skipped.'
                        }
                    }
                }
            }
        }

        // Execute only failures loaded from the earlier build; never rerun its passing scenarios.
        stage('Manually Rerun Failed Scenarios') {
            when {
                expression { params.EXECUTION_ACTION == 'manual-rerun' }
            }
            steps {
                withCredentials([file(credentialsId: 'qa-automation-properties',
                                      variable: 'ENV_CONFIG_FILE')]) {
                    script {
                        // Ensure Cucumber has a nonempty list before invoking the rerun profile.
                        String failures = fileExists('target/rerun.txt') ? readFile('target/rerun.txt').trim() : ''
                        if (!failures) {
                            error('No failed scenarios were retrieved for manual rerun.')
                        }
                        // Keep rerun.txt intact: Maven clean would delete the file before Cucumber reads it.
                        int exitCode = bat(returnStatus: true, script: '''@echo off
REM Run only the entries in target/rerun.txt using the selected browser.
mvn -B test -Prerun "-DtestngSuiteFile=testng-rerun.xml" "-Dbrowser=%BROWSER%" "-DexecutionMode=%EXECUTION_MODE%" "-DgridUrl=%GRID_URL%" "-Dheadless=%HEADLESS%" "-DdataProviderThreadCount=1" "-Denv=qa"
''')
                        // Save manual rerun results in a separate artifact folder for this new build.
                        env.MANUAL_RERUN_EXIT_CODE = exitCode.toString()
                        echo "Manual rerun Maven exit code: ${env.MANUAL_RERUN_EXIT_CODE}"
                        powershell '''
# Copy manual retry evidence into its own report directory.
$ErrorActionPreference = 'Stop'
$destination = 'target/ci-results/manual'
New-Item -ItemType Directory -Path $destination -Force | Out-Null
Copy-Item 'target/rerun.txt' "$destination/source-rerun.txt" -Force
if (Test-Path 'target/surefire-reports') {
    Copy-Item 'target/surefire-reports' "$destination/surefire-reports" -Recurse -Force
}
if (Test-Path 'target/extent-reports') {
    Copy-Item 'target/extent-reports' "$destination/extent-reports" -Recurse -Force
}
if (Test-Path 'target/cucumber-reports') {
    Copy-Item 'target/cucumber-reports' "$destination/cucumber-reports" -Recurse -Force
}
'''
                    }
                }
            }
        }

        // Make the Jenkins result communicate whether initial failures recovered or persisted.
        stage('Evaluate Test Outcome') {
            when {
                // A prior checkout / tool / Grid error already fails Jenkins automatically.
                expression { params.EXECUTION_ACTION == 'run-new-tests' && env.MAIN_RUN_EXIT_CODE != null }
            }
            steps {
                script {
                    if (env.MAIN_RUN_EXIT_CODE == '0') {
                        // All tests passed on their first attempt.
                        echo 'Initial test run passed; no rerun was necessary.'
                    } else if (env.RERUN_EXIT_CODE == '0') {
                        // Show a recovered failure as unstable, not a clean pass.
                        currentBuild.result = 'UNSTABLE'
                        echo 'Initial tests failed but retry passed: marking build UNSTABLE.'
                    } else {
                        // Keep persistent failures (including intentional ones) visible as build failures.
                        currentBuild.result = 'FAILURE'
                        echo 'Test failure persisted, rerun was skipped, or retry could not run: marking build FAILURE.'
                    }
                }
            }
        }

        // Mark a manual rerun build based on the newly executed failures only.
        stage('Evaluate Manual Rerun Outcome') {
            when {
                expression { params.EXECUTION_ACTION == 'manual-rerun' }
            }
            steps {
                script {
                    if (env.MANUAL_RERUN_EXIT_CODE == '0') {
                        echo 'All manually retried scenarios passed in this build.'
                    } else {
                        currentBuild.result = 'FAILURE'
                        echo 'One or more manually retried scenarios still failed.'
                    }
                }
            }
        }
    }

    // Publish the original, automatic-retry, and manual-retry results separately.
    post {
        always {
            // Record separately saved JUnit XML results from each execution mode.
            junit allowEmptyResults: true,
                  testResults: 'target/ci-results/initial/surefire-reports/*.xml,target/ci-results/rerun/surefire-reports/*.xml,target/ci-results/manual/surefire-reports/*.xml'

            // Generate and publish a browser-wise summary for cross-browser initial runs.
            // Read the preserved TestNG XML; do not rerun or alter any test cases.
            script {
                if (params.EXECUTION_ACTION == 'run-new-tests' &&
                    params.RUN_TYPE == 'cross-browser' &&
                    fileExists('target/ci-results/initial/surefire-reports/testng-results.xml')) {
                    int summaryExitCode = bat(
                        returnStatus: true,
                        script: 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\\Generate-BrowserSummary.ps1" -InputXml "target\\ci-results\\initial\\surefire-reports\\testng-results.xml" -OutputHtml "target\\ci-results\\initial\\browser-summary\\index.html"'
                    )
                    if (summaryExitCode == 0 && fileExists('target/ci-results/initial/browser-summary/index.html')) {
                        publishHTML(target: [
                            allowMissing: false,
                            alwaysLinkToLastBuild: true,
                            keepAll: true,
                            reportDir: 'target/ci-results/initial/browser-summary',
                            reportFiles: 'index.html',
                            reportName: 'Cross-Browser Test Summary'
                        ])
                    } else {
                        echo "Browser summary generation failed (exit code ${summaryExitCode}); existing test reports are unaffected."
                    }
                } else {
                    echo 'Cross-browser summary not applicable to this build; skipping.'
                }
            }

            // Publish a report only if its HTML entry file exists in this build's workspace.
            script {
                // Show the initial report only for a new test execution.
                if (fileExists('target/ci-results/initial/extent-reports/SparkReport/Spark.html')) {
                    publishHTML(target: [
                        allowMissing: true,
                        alwaysLinkToLastBuild: true,
                        keepAll: true,
                        reportDir: 'target/ci-results/initial/extent-reports',
                        reportFiles: 'SparkReport/Spark.html',
                        reportName: 'Extent Spark Report - Initial'
                    ])
                } else {
                    echo 'No initial Extent report in this build; skipping publication.'
                }

                // Show the automatic-rerun report only if failed scenarios were retried.
                if (fileExists('target/ci-results/rerun/extent-reports/SparkReport/Spark.html')) {
                    publishHTML(target: [
                        allowMissing: true,
                        alwaysLinkToLastBuild: true,
                        keepAll: true,
                        reportDir: 'target/ci-results/rerun/extent-reports',
                        reportFiles: 'SparkReport/Spark.html',
                        reportName: 'Extent Spark Report - Rerun'
                    ])
                } else {
                    echo 'No automatic-rerun Extent report in this build; skipping publication.'
                }

                // Show the manual-rerun report only when a prior build's failures were rerun.
                if (fileExists('target/ci-results/manual/extent-reports/SparkReport/Spark.html')) {
                    publishHTML(target: [
                        allowMissing: true,
                        alwaysLinkToLastBuild: true,
                        keepAll: true,
                        reportDir: 'target/ci-results/manual/extent-reports',
                        reportFiles: 'SparkReport/Spark.html',
                        reportName: 'Extent Spark Report - Manual Rerun'
                    ])
                } else {
                    echo 'No manual-rerun Extent report in this build; skipping publication.'
                }
            }

            // Archive all generated evidence, including the initial failed-scenario list.
            archiveArtifacts(
                artifacts: 'target/ci-results/**,logs/*.log',
                allowEmptyArchive: true
            )
// Send one email after each Jenkins execution.
script {
    def result = currentBuild.currentResult
    def previousResult = currentBuild.previousBuild?.result

    // Distinguish a recovered build from a normal successful build.
    def notificationStatus =
        (result == 'SUCCESS' && previousResult == 'FAILURE')
            ? 'RECOVERED'
            : result

    def browsers = (params.RUN_TYPE == 'cross-browser')
        ? 'Chrome, Firefox, Edge'
        : params.BROWSER

    emailext(
        to: '$DEFAULT_RECIPIENTS',
        mimeType: 'text/plain',
        subject: "[${notificationStatus}] ${env.JOB_NAME} #${env.BUILD_NUMBER}",
        body: """
JENKINS AUTOMATION EXECUTION REPORT

Build Status: ${notificationStatus}
Job: ${env.JOB_NAME}
Build Number: ${env.BUILD_NUMBER}

Execution Action: ${params.EXECUTION_ACTION}
Run Type: ${params.RUN_TYPE}
Browsers: ${browsers}
Execution Mode: ${params.EXECUTION_MODE}
Cucumber Tags: ${params.TAGS}
Headless: ${params.HEADLESS}
Auto Rerun Enabled: ${params.AUTO_RERUN_FAILED}

Build URL:
${env.BUILD_URL}

For detailed test results, screenshots, browser-wise
statistics, and Extent reports, open the Jenkins build page.

This notification was generated automatically by Jenkins.
"""
    )
}
        }
    }
}