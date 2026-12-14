# iyl as a container image: the release's static binary and a CA bundle, on
# an empty base. About 5 MB, nothing to patch, no shell.
#
#   docker run --rm ghcr.io/sdogruyol/iyl http://host.docker.internal:3000 -d 30s --max-p99 250ms
#
# The release workflow builds it from the binaries it has just built, so the
# image runs the same bytes as the files on the release page. To build it
# yourself, lay the release's two Linux binaries out by platform:
#
#   image/linux/amd64/iyl   (iyl-linux-x86_64)
#   image/linux/arm64/iyl   (iyl-linux-aarch64)
#   docker buildx build --platform linux/amd64,linux/arm64 -t iyl .

# The bundle is the same on every architecture, so it is fetched once, on the
# machine that builds, whatever the image is for.
FROM --platform=$BUILDPLATFORM alpine:3.20 AS certs
RUN apk add --no-cache ca-certificates

FROM scratch
ARG TARGETPLATFORM
LABEL org.opencontainers.image.title="iyl" \
      org.opencontainers.image.description="A CI-first HTTP load tester with honest latency" \
      org.opencontainers.image.source="https://github.com/sdogruyol/iyl" \
      org.opencontainers.image.licenses="MIT"
COPY --from=certs /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY image/${TARGETPLATFORM}/iyl /iyl
USER 65532:65532
ENTRYPOINT ["/iyl"]
