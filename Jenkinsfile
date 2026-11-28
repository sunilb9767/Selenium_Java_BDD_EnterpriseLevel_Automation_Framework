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

        // Execute either the parallel cross-browser suite or the selected single-browser suite.
        stage('Run Selenium Tests') {
            steps {
                // Temporarily expose the secured QA properties file as ENV_CONFIG_FILE for this stage.
                withCredentials([file(credentialsId: 'qa-automation-properties',
                                      variable: 'ENV_CONFIG_FILE')]) {
                    // Run Groovy control-flow logic to select which Maven test suite to execute.
                    script {
                        // Use all three Selenium Grid browsers when cross-browser mode is selected.
                        if (params.RUN_TYPE == 'cross-browser') {
                            // Cross-browser testing depends on Selenium Grid, so do not allow local mode.
                            if (params.EXECUTION_MODE != 'remote') {
                                error('Cross-browser runs require EXECUTION_MODE=remote.') // Stop on an invalid combination.
                            }
                            // Start TestNG's cross-browser suite and pass Jenkins options to Maven/Cucumber.
                            bat '''@echo off
REM Suppress echoing the command; Maven will still display its test output.
REM Select the cross-browser TestNG XML, three runners, and three parallel browser test threads.
REM Use the chosen Cucumber tag filter through the TAGS environment variable.
mvn -B clean test "-DtestngSuiteFile=testng-crossbrowser.xml" "-DexecutionMode=remote" "-DgridUrl=%GRID_URL%" "-Dheadless=%HEADLESS%" "-Dcucumber.filter.tags=%TAGS%" "-DdataProviderThreadCount=1" "-Dparallel=tests" "-DthreadCount=3" "-Drunner.count=3" "-Denv=qa"
'''
                        } else {
                            // Run only the browser selected in BROWSER using the single-browser TestNG suite.
                            bat '''@echo off
REM Suppress echoing the command; Maven will still display its test output.
REM Use the selected browser, local/remote mode, and chosen Cucumber tag filter.
mvn -B clean test "-DtestngSuiteFile=testng.xml" "-Dbrowser=%BROWSER%" "-DexecutionMode=%EXECUTION_MODE%" "-DgridUrl=%GRID_URL%" "-Dheadless=%HEADLESS%" "-Dcucumber.filter.tags=%TAGS%" "-DdataProviderThreadCount=1" "-Denv=qa"
'''
                        }
                    }
                }
            }
        }
    }

    // Perform report publishing after the pipeline finishes, whether the build passes or fails.
    post {
        always { // Run these reporting actions after every build outcome.
            // Publish TestNG/Surefire XML results to the Jenkins Tests page.
            junit allowEmptyResults: true,          // Do not fail report publishing when no XML exists, e.g. on early failure.
                  testResults: '**/target/surefire-reports/*.xml' // Find generated Surefire XML reports in the workspace.

            // Publish the Extent Spark HTML report as a link on the Jenkins build page.
            publishHTML(target: [
                allowMissing: true,                  // Do not fail the build if the HTML report was not generated.
                alwaysLinkToLastBuild: true,         // Make the latest published report accessible from the job.
                keepAll: true,                       // Preserve the HTML report for each Jenkins build.
                reportDir: 'target/extent-reports/SparkReport', // Folder containing the generated HTML report.
                reportFiles: 'Spark.html',           // HTML file to display when the report link is opened.
                reportName: 'Extent Spark Report'    // Label shown for the report in the Jenkins interface.
            ])

            // Save PDF, Cucumber JSON, and execution logs as downloadable build artifacts.
            archiveArtifacts(
                artifacts: 'target/extent-reports/PdfReport/*.pdf,target/cucumber-reports/*.json,logs/*.log', // Files to archive.
                allowEmptyArchive: true              // Do not fail archiving when no matching artifacts were produced.
            )
        }
    }
}