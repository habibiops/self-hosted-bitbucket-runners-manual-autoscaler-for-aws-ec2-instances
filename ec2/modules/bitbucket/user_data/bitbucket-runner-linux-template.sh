#!/bin/bash

set -Eeuo pipefail

readonly HOME_DIR="${user_data_template.HOME_DIR}"

sudo apt update && sudo apt install -y git \
  jq \
  curl \
  docker.io \
  docker-compose

git clone https://github.com/habibiops/self-hosted-bitbucket-runners-manual-autoscaler-for-aws-ec2-instances.git "$HOME_DIR/bitbucket-runner"
cd "$HOME_DIR/bitbucket-runner"

cat > runner.env <<'EOF'
WORKSPACE=${replace(user_data_template.WORKSPACE, "$", "$$")}
AWS_REGION=${replace(user_data_template.AWS_REGION, "$", "$$")}
SECRET_ID=${replace(user_data_template.SECRET_ID, "$", "$$")}
RUNNER_NAME=${replace(coalesce(user_data_template.RUNNER_NAME, "ec2"), "$", "$$")}
RUNNER_LABELS='${replace(jsonencode(coalesce(user_data_template.RUNNER_LABELS, ["aws", "ec2"])), "$", "$$")}'
DEBUG=${replace(tostring(coalesce(user_data_template.DEBUG, 0)), "$", "$$")}
EOF

OWNER=$(stat -c '%U:%G' "$HOME_DIR")
chown -R "$OWNER" "$HOME_DIR/bitbucket-runner"

sudo docker compose up -d --build --scale runner=${user_data_template.RUNNER_COUNT}
