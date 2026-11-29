#!/bin/bash

set -Eeuo pipefail

if [[ -z ${WORKSPACE:-} ]]; then
    echo "[WARN]:  Set WORKSPACE to the workspace id" >&2
    exit 1
fi
if [[ -z ${ACCESS_TOKEN:-} ]]; then
    if [[ -z ${AWS_REGION:-} || -z ${SECRET_ID:-} ]]; then
        echo "[WARN]:  Set ACCESS_TOKEN or both AWS_REGION and SECRET_ID" >&2
        exit 1
    fi
    echo "[INFO]:  Get secret value of $SECRET_ID" >&2
    if ! secret_response=$(aws secretsmanager get-secret-value \
        --region "$AWS_REGION" \
        --secret-id "$SECRET_ID" \
        --output json 2>/dev/null); then
        echo "[WARN]:  Failed to fetch access token from Secrets Manager" >&2
        exit 1
    fi
    if ! ACCESS_TOKEN=$(jq -er '.SecretString | strings | select(length > 0 and (test("\\s") | not))' <<<"$secret_response" 2>/dev/null); then
        echo "[WARN]:  Secrets Manager SecretString must contain a non-empty, whitespace-free access token" >&2
        exit 1
    fi
    unset secret_response
fi

labels=${RUNNER_LABELS-'["aws", "ec2"]'}
if ! jq -se 'length == 1 and (.[0] | type == "array" and all(.[]; type == "string" and length > 0))' <<<"$labels" >/dev/null 2>&1; then
    echo "[WARN]:  RUNNER_LABELS must be a JSON array of non-empty strings" >&2
    exit 1
fi

readonly AUTH_HEADER="Bearer $ACCESS_TOKEN"
readonly WORKSPACE_API="https://api.bitbucket.org/2.0/workspaces/$WORKSPACE"
readonly RUNNERS_API="$WORKSPACE_API/pipelines-config/runners"
runner_uuid=""
child=""

function request() {
    local stage=$1 method=$2 url=$3
    local response body status result
    shift 3
    echo "[INFO]:  $stage ($method $url)" >&2
    if response=$(curl -sS --globoff --max-time 10 \
        -w '\n%{http_code}' \
        -X "$method" \
        -H "Authorization: $AUTH_HEADER" \
        "$@" "$url"); then
        result=0
    else
        result=$?
    fi
    status=${response##*$'\n'}
    body=${response%$'\n'*}
    if [[ $response != *$'\n'* ]]; then
        body=""
    fi
    if [[ ${DEBUG:-0} == 1 ]]; then
        echo "[DEBUG]:  $stage response (may contain sensitive information):" >&2
        if [[ -n $body ]]; then
            if ! jq . <<<"$body" >&2 2>/dev/null; then
                printf '%s\n' "$body" >&2
            fi
        fi
    fi
    if (( result != 0 )) || [[ ! $status =~ ^2[0-9][0-9]$ ]]; then
        [[ $status =~ ^[0-9]{3}$ ]] || status=unknown
        echo "[WARN]:  failed to $stage (HTTP $status, curl exit $result)" >&2
        return 1
    fi
    printf '%s' "$body"
}

function cleanup() {
    if [[ -n $child ]]; then
        kill -TERM "$child" 2>/dev/null || true
        wait "$child" 2>/dev/null || true
        child=""
    fi
    if [[ -n $runner_uuid ]]; then
        if ! request "delete runner" DELETE "$RUNNERS_API/$runner_uuid" >/dev/null; then
            echo "[WARN]:  Failed to remove runner $runner_uuid; remove it in Bitbucket manually" >&2
        fi
    fi
}


trap cleanup EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

workspace_data=$(request "fetch workspace" GET "$WORKSPACE_API")
if ! ACCOUNT_UUID=$(jq -er '.uuid | strings | select(length > 0)' <<<"$workspace_data"); then
    echo "[WARN]:  workspace response has no valid UUID" >&2
    exit 1
fi

name=${RUNNER_NAME:-ec2}
payload=$(jq -n --arg name "$name" --argjson labels "$labels" '{name: $name, labels: $labels}')
registration=$(request "register runner" POST "$RUNNERS_API" \
    -H 'Content-Type: application/json' \
    --data "$payload")
if ! runner_uuid=$(jq -er '.uuid | strings | select(test("^\\{?[a-fA-F0-9-]+\\}?$"))' <<<"$registration"); then
    echo "[WARN]:  registration response has no valid runner UUID; check for a stale registration" >&2
    exit 1
fi

RUNNER_UUID=$runner_uuid
if ! OAUTH_CLIENT_ID=$(jq -er '.oauth_client.id | strings | select(length > 0)' <<<"$registration"); then
    echo "[WARN]:  registration response lacks an OAuth client ID" >&2
    exit 1
fi
if ! OAUTH_CLIENT_SECRET=$(jq -er '.oauth_client.secret | strings | select(length > 0)' <<<"$registration"); then
    echo "[WARN]:  registration response lacks an OAuth client secret" >&2
    exit 1
fi

export ACCOUNT_UUID
export RUNNER_UUID
export OAUTH_CLIENT_ID
export OAUTH_CLIENT_SECRET
echo "[INFO]:  Registered runner $name ($RUNNER_UUID)"

cd /opt/atlassian/pipelines/runner
echo "[INFO]:  Starting runner $RUNNER_UUID" >&2
./entrypoint.sh &
child=$!
set +e
wait "$child"
status=$?
set -e
child=""
exit "$status"
