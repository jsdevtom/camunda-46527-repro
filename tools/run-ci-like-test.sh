#!/usr/bin/env bash

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NETWORK_NAME="${NETWORK_NAME:-camunda-46527-repro-net}"
DIND_NAME="${DIND_NAME:-camunda-46527-repro-dind}"
RUNNER_NAME="${RUNNER_NAME:-camunda-46527-repro-runner}"
DIND_IMAGE="${DIND_IMAGE:-docker:28.0.4-dind}"
RUNNER_IMAGE="${RUNNER_IMAGE:-camunda-46527-repro:test-runner}"
STORAGE_DRIVER="${STORAGE_DRIVER:-overlay2}"
TEST_TASK_ARGS="${TEST_TASK_ARGS:-test --tests com.example.camunda46527repro.Camunda46527ReproApplicationTests --stacktrace --info}"

cleanup() {
  docker rm -f "${RUNNER_NAME}" >/dev/null 2>&1 || true
  docker rm -f "${DIND_NAME}" >/dev/null 2>&1 || true
  docker network rm "${NETWORK_NAME}" >/dev/null 2>&1 || true
}

wait_for_dind() {
  echo "Waiting for dind daemon ${DIND_NAME} to be ready"
  local retries=60

  for ((i = 1; i <= retries; i++)); do
    if docker exec "${DIND_NAME}" sh -c "docker version >/dev/null 2>&1"; then
      return 0
    fi
    sleep 1
  done

  echo "DinD daemon did not become ready" >&2
  docker logs "${DIND_NAME}" || true
  exit 1
}

trap cleanup EXIT

cleanup

echo "Creating outer Docker network ${NETWORK_NAME}"
docker network create "${NETWORK_NAME}" >/dev/null

echo "Pulling dind image ${DIND_IMAGE} on outer daemon"
docker pull "${DIND_IMAGE}" >/dev/null

if [[ -n "${DOCKERHUB_USERNAME:-}" && -n "${DOCKERHUB_PASSWORD:-}" ]]; then
  echo "Logging outer daemon into docker.io"
  printf '%s' "${DOCKERHUB_PASSWORD}" | docker login --username "${DOCKERHUB_USERNAME}" --password-stdin docker.io >/dev/null
fi

echo "Building runner image ${RUNNER_IMAGE} on outer daemon"
docker build -t "${RUNNER_IMAGE}" -f "${REPO_DIR}/Dockerfile.test" "${REPO_DIR}"

echo "Starting sibling dind service container ${DIND_NAME}"
docker run --privileged -d --name "${DIND_NAME}" \
  --network "${NETWORK_NAME}" \
  --network-alias docker \
  -e DOCKER_TLS_CERTDIR= \
  "${DIND_IMAGE}" \
  "--storage-driver=${STORAGE_DRIVER}" >/dev/null

wait_for_dind

if [[ -n "${DOCKERHUB_USERNAME:-}" && -n "${DOCKERHUB_PASSWORD:-}" ]]; then
  echo "Logging inner dind daemon into docker.io"
  docker exec "${DIND_NAME}" sh -c "printf '%s' \"${DOCKERHUB_PASSWORD}\" | docker login --username \"${DOCKERHUB_USERNAME}\" --password-stdin docker.io" >/dev/null
fi

echo "Starting sibling job container ${RUNNER_NAME}"
docker run --rm --name "${RUNNER_NAME}" \
  --network "${NETWORK_NAME}" \
  -e DOCKER_HOST=tcp://docker:2375 \
  -e DOCKER_TLS_CERTDIR= \
  -e DOCKER_DRIVER="${STORAGE_DRIVER}" \
  -e SPRING_PROFILES_ACTIVE=test \
  "${RUNNER_IMAGE}" \
  sh -lc "./gradlew ${TEST_TASK_ARGS}"
