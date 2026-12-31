# Rails base images

[![Images](https://github.com/reallyenglish-global/rails-base-images/actions/workflows/images.yml/badge.svg)](https://github.com/reallyenglish-global/rails-base-images/actions/workflows/images.yml)

Reusable Linux/amd64 Ruby layers for Rails applications. Every target includes Node.js 24 and pnpm 10.29.3. The application owns Rails, its lockfiles, private dependencies and startup command. No application checkout or registry token is needed to build these images.

| Target | Ruby / OS | Preinstalled components |
| --- | --- | --- |
| `rails` | 4.1.0 Alpine | Ruby + Node baseline |
| `rails-slim` | 4.0.10 Debian slim | Ruby + Node baseline |
| `turtle` | 4.1.0 Alpine | pg, ffi, gRPC, protobuf, common types, rake, Bundler 4.0.20 |
| `rex` | 4.0.10 Debian slim | pg, ffi, Puma, nio4r, SassC, Bootsnap, msgpack, Bundler 4.0.20 |
| `wfb` | 4.0.10 Debian slim | pg, ffi, Puma, nio4r, Bundler 4.0.10 |
| `n2r` | 4.0.10 Debian slim | pg, ffi, Puma, nio4r, Bundler 4.0.20 |

## Build and verify

```sh
make local PROFILE=turtle    # build, then smoke-test with networking disabled
make ci                      # all six profiles
```

Use Docker with Buildx. The first gRPC build can take over an hour. Keep the BuildKit cache. Only changes upstream of `rpc` (including its checksum list) should invalidate the C++ layer. The default is four compiler jobs; pass `--build-arg GRPC_RUBY_BUILD_PROCS=2` on memory-constrained builders. Use `--target` explicitly.

The final images run as UID 1000 without a compiler. Prefer copying the prebuilt gems into a matching builder rather than installing packages at runtime. For example, after `make local PROFILE=turtle`, with the local Docker builder:

```dockerfile
FROM rails-base-local:turtle AS seed
FROM ruby:4.1.0-alpine AS app-build
RUN apk add --no-cache build-base libpq-dev yaml-dev git linux-headers libffi-dev
COPY --from=seed /bundle /bundle
ENV BUNDLE_PATH=/bundle BUNDLE_FROZEN=true
WORKDIR /app
COPY Gemfile Gemfile.lock ./
RUN bundle install && bundle check
```

Use the same Ruby ABI, libc, CPU architecture and shared libraries throughout. Check the selected gem versions against your own lock. A different version or platform can force a rebuild. These are not drop-in replacements for jemalloc production images. Test your app separately before adoption.

## Supply chain and releases

- Only public inputs are allowed. Base image indexes and GitHub Actions are digest/commit pinned. Gem files are verified against `pins/*.sha256` before local installation. pnpm is verified against its SHA-512. OS packages come from the distribution repositories at build time, so rebuilds are not bit-identical.
- Check upstream checksums and transitive dependencies before editing pins. Update the smoke tests alongside a version change. Dependabot monitors Docker and Actions. Weekly clean builds check for drift.
- Pushes to main and PRs use read-only GitHub-hosted CI. Smoke tests run as non-root with no network, no capabilities and a read-only filesystem. Passing these checks does not certify an absence of vulnerabilities.
- Publishing is off by default. After review, dispatch **Images** on main with `publish` enabled. Only a passing matrix unlocks the publish jobs. Each job tests the image it pushes, tags it by commit SHA and attests the registry digest. Consume `ghcr.io/reallyenglish-global/rails-base-images/<profile>@sha256:<digest>` after checking the attestation with `gh attestation verify oci://<reference> --repo reallyenglish-global/rails-base-images`. Package visibility is separate from repository visibility.
