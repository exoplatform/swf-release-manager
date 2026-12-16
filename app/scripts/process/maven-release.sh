#!/bin/bash -eu
set -o pipefail

# Maven arguments giving the POM properties that describe the released project:
# - github.repo: owner/name of the GitHub repository, read from the origin of the clone (scm and
#   issueManagement URLs of the POM, hence the links of the SBOM)
# - jenkins.job.name: the Jenkins job that runs the release ($RELEASE_JENKINS_JOB, by default
#   release-manager/exo-release-multiple-projects), for the ciManagement URL; a folder separator
#   becomes /job/, as in a Jenkins URL
# A value that is missing, or has characters other than letters, digits, '.', '_', '-' and '/', is left out.
# They reach the forked build through -Darguments.
function maven_project_metadata_args {
  local project=$1
  local args=""
  local origin repo job

  origin=$(git -C $PRJ_DIR/$project remote get-url origin 2>/dev/null || true)
  repo=$(sed -E 's#^(https://|git@)github\.com[:/]##; s#\.git$##' <<< "$origin")
  if [[ "$repo" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
    args="-Dgithub.repo=$repo"
  fi

  job=${RELEASE_JENKINS_JOB:-release-manager/exo-release-multiple-projects}
  job=${job//\//\/job\/}
  if [[ "$job" =~ ^[A-Za-z0-9._/-]+$ ]]; then
    args="$args -Djenkins.job.name=$job"
  fi
  echo $args
}

#
# 1- Execute release:prepare Maven command
# 2- Store release status in release.json
#
function maven_prepare_release {
  # log status
  release_status_write_step $MAVEN_RELEASE_PREPARE $STATUS_IN_PROGESS

  # init
  project=$1
  isTestsSkipped=$2
  tag=$3
  releaseVersion=$4
  devVersion=$5
  issueId=$6
  description=$7

  releaseArgsSkipTests=""
  if [ $isTestsSkipped = true ]; then
    releaseArgsSkipTests="-DskipTests"
  fi
  releaseArgsMetadata=$(maven_project_metadata_args $project)

  # Execute maven release prepare command (Don't push change on remote repository)
  mvnCommand $project release:prepare -DpushChanges=false "-Darguments=${releaseArgsSkipTests} ${releaseArgsMetadata}" -Dtag=$tag -DsignTag=true -DreleaseVersion=$releaseVersion -DdevelopmentVersion=$devVersion -DscmCommentPrefix="[exo-release]($exo_user) $issueId: $description"

 # log status
 release_status_write_step $MAVEN_RELEASE_PREPARE $STATUS_DONE
}


# Execute release:perform Maven command
# * Add the ability to skip tests for release-perform
#
# 1- Check release args (skipTest or not)
# 2- Execute maven release perform command with local branch
# 3- Drop release branch and clean useless commits
function maven_perform_release {
  # init
  project=$1
  isTestsSkipped=$2
  releaseVersion=$3
  releaseArgs="-DlocalCheckout=true"
  releaseArgsSkipTests=""

  # log status
  release_status_write_step $MAVEN_RELEASE_PERFORM $STATUS_IN_PROGESS

  if [ $isTestsSkipped = true ]; then
    releaseArgsSkipTests="-DskipTests"
  fi
  releaseArgsMetadata=$(maven_project_metadata_args $project)

  # Execute maven release perform command
  mvnCommand $project release:perform $releaseArgs "-Darguments=${releaseArgsSkipTests} ${releaseArgsMetadata} -DaltDeploymentRepository=local::default::file://${LOCAL_STAGING_DIR}"

  # log status
  release_status_write_step $MAVEN_RELEASE_PERFORM $STATUS_DONE
}
