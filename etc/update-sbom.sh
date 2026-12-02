#!/usr/bin/env bash

# Fail fast so that callers (e.g. `rake update:all`) don't continue past a failed step.
set -euo pipefail

SCRIPT_DIR=$(dirname ${BASH_SOURCE[0]})
ROOT_DIR=$(realpath "${SCRIPT_DIR}/../")
VERSION_FILE="${ROOT_DIR}/lib/libmongocrypt_helper/version.rb"
PURLS_FILE="${ROOT_DIR}/purls.txt"

# Always clean up the purls file, even if a later step fails.
trap 'rm -f "$PURLS_FILE"' EXIT

# Extract libmongocrypt version from version file. The sequence "'\''" in sed matches a single quote
LIBMONGOCRYPT_VERSION=$(grep -e "LIBMONGOCRYPT_VERSION = " ${VERSION_FILE} | sed -n -e 's/^.*LIBMONGOCRYPT_VERSION = '\''\(.*\)'\''$/\1/p')

# Generate purls file from stored versions
echo "pkg:github/mongodb/libmongocrypt@${LIBMONGOCRYPT_VERSION}" > $PURLS_FILE

# Log in to the DevProd Platforms ECR registry. Requires membership in the
# devprod-platforms-ecr-users Okta group and an AWS SSO profile — see
# https://docs.devprod.prod.corp.mongodb.com/devprod-platforms-ecr#from-your-laptop
profile="${DEVPROD_PLATFORMS_ECR_AWS_PROFILE:-ECRScopedAccess-901841024863}"

if ! command -v aws >/dev/null 2>&1; then
  echo "The AWS CLI ('aws') is required to log in to the DevProd Platforms ECR." >&2
  echo "Install it (e.g. 'brew install awscli'), then set up the '$profile' profile:" >&2
  echo "  aws configure sso" >&2
  echo "See https://docs.devprod.prod.corp.mongodb.com/devprod-platforms-ecr#from-your-laptop" >&2
  exit 1
fi

if ! aws ecr get-login-password --region us-east-1 --profile "$profile" \
    | docker login --username AWS --password-stdin 901841024863.dkr.ecr.us-east-1.amazonaws.com; then
  echo "" >&2
  echo "Failed to log in to the DevProd Platforms ECR using AWS profile '$profile'." >&2
  echo "Make sure you are in the devprod-platforms-ecr-users group in MANA, that the profile" >&2
  echo "exists ('aws configure sso'), and that your session is current:" >&2
  echo "  aws sso login --profile $profile" >&2
  echo "See https://docs.devprod.prod.corp.mongodb.com/devprod-platforms-ecr#from-your-laptop" >&2
  exit 1
fi

# Use silkbomb to update the sbom.json file
docker run --platform="linux/amd64" -it --rm -v ${ROOT_DIR}:/pwd \
  901841024863.dkr.ecr.us-east-1.amazonaws.com/release-infrastructure/silkbomb:2.0 \
  update --sbom-in /pwd/sbom.json --purls /pwd/purls.txt --sbom-out /pwd/sbom.json
