// Windows Jenkins pipeline for the Selenium Java BDD framework.
// Prerequisites: Jenkins tools JDK-21 and Maven-3.9;
// QA secret-file credential qa-automation-properties;
// ConfigReader supports ENV_CONFIG_FILE;
// Selenium Grid reachable at the configured GRID_URL for remote execution.
// Run only on a trusted, appropriately permissioned Windows build node.

pipeline {
    agent any  // Local learning setup only; use a dedicated labeled build agent later.

    tools {
        jdk 'JDK-21'
        maven 'Maven-3.9'
    }

    parameters {
        choice(name: 'RUN_TYPE', choices: ['single-browser', 'cross-browser'],
               description: 'Single browser or Chrome + Firefox + Edge')
        choice(name: 'BROWSER', choices: ['chrome', 'firefox', 'edge'],
               description: 'Used for single-browser runs only')
        choice(name: 'EXECUTION_MODE', choices: ['remote', 'local'],
               description: 'Remote uses Selenium Grid; local uses a browser on the agent')
        choice(name: 'TAGS', choices: ['@smoke', '@regression'],
               description: 'Cucumber scenarios to execute')
        booleanParam(name: 'HEADLESS', defaultValue: true,
                     description: 'Run browser without a visible window')
    }

    environment {
        GRID_URL = 'http://127.0.0.1:4444'
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '30'))
        timeout(time: 60, unit: 'MINUTES')
        skipDefaultCheckout(true)
    }

    stages {
        stage('Checkout GitHub') {
            steps {
                checkout scm
            }
        }

        stage('Verify Java and Maven') {
            steps {
                bat '''@echo off
java -version
mvn -version
'''
            }
        }

        stage('Check Selenium Grid') {
            when {
                expression { params.EXECUTION_MODE == 'remote' }
            }
            steps {
                powershell '''
$ErrorActionPreference = 'Stop'
$status = Invoke-RestMethod -Uri "$env:GRID_URL/status" -TimeoutSec 15
if (-not $status.value.ready) {
    throw 'Selenium Grid is not ready. Start Grid before the build.'
}
Write-Output 'Selenium Grid is ready.'
'''
            }
        }

        stage('Run Selenium Tests') {
            steps {
                withCredentials([file(credentialsId: 'qa-automation-properties',
                                      variable: 'ENV_CONFIG_FILE')]) {
                    script {
                        if (params.RUN_TYPE == 'cross-browser') {
                            if (params.EXECUTION_MODE != 'remote') {
                                error('Cross-browser runs require EXECUTION_MODE=remote.')
                            }
                            bat '''@echo off
mvn -B clean test "-DtestngSuiteFile=testng-crossbrowser.xml" "-DexecutionMode=remote" "-DgridUrl=%GRID_URL%" "-Dheadless=%HEADLESS%" "-Dcucumber.filter.tags=%TAGS%" "-DdataProviderThreadCount=1" "-Dparallel=tests" "-DthreadCount=3" "-Drunner.count=3" "-Denv=qa"
'''
                        } else {
                            bat '''@echo off
mvn -B clean test "-DtestngSuiteFile=testng.xml" "-Dbrowser=%BROWSER%" "-DexecutionMode=%EXECUTION_MODE%" "-DgridUrl=%GRID_URL%" "-Dheadless=%HEADLESS%" "-Dcucumber.filter.tags=%TAGS%" "-DdataProviderThreadCount=1" "-Denv=qa"
'''
                        }
                    }
                }
            }
        }
    }

    post {
        always {
            junit allowEmptyResults: true,
                  testResults: '**/target/surefire-reports/*.xml'

            publishHTML(target: [
                allowMissing: true,
                alwaysLinkToLastBuild: true,
                keepAll: true,
                reportDir: 'target/extent-reports/SparkReport',
                reportFiles: 'Spark.html',
                reportName: 'Extent Spark Report'
            ])

            archiveArtifacts(
                artifacts: 'target/extent-reports/PdfReport/*.pdf,target/cucumber-reports/*.json,logs/*.log',
                allowEmptyArchive: true
            )
        }
    }
}