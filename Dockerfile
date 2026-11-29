ARG RUNNER_IMAGE=docker-public.packages.atlassian.com/sox/atlassian/bitbucket-pipelines-runner:7
FROM ${RUNNER_IMAGE}

USER root

RUN apt-get update && apt-get install -y --no-install-recommends bash \
    curl \
    jq \
    unzip \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip" \
  && unzip awscliv2.zip \
  && ./aws/install \
  && rm awscliv2.zip \
  && rm -rf ./aws

COPY start.sh /usr/local/bin/start-self-hosted-runner

RUN chmod 755 /usr/local/bin/start-self-hosted-runner

ENTRYPOINT ["/usr/local/bin/start-self-hosted-runner"]
