FROM node:24-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f AS node-musl
FROM node:24-trixie-slim@sha256:fc3d17e5f2086c620cceb5410af6a7b1e44e6e3079865fbd991101784c896fe6 AS node-gnu
FROM ruby:4.1.0-alpine@sha256:f349524e251e49b841eb3211f59a7d817d1c500be936c122f6b7f8bed66508da AS alpine
RUN apk add --no-cache libstdc++ libffi postgresql-libs tzdata
FROM ruby:4.0.10-slim@sha256:a8dbaa17068941812c9eeee3cfccf8ee4e46ca862eb70edf12659bc261b49f57 AS slim
RUN apt-get update && apt-get install -y --no-install-recommends libpq5 libstdc++6 tzdata && rm -rf /var/lib/apt/lists/*

FROM alpine AS compiler
RUN apk add --no-cache build-base libffi-dev libpq-dev linux-headers yaml-dev curl git
COPY install-gems /usr/local/bin/
ENV GEM_HOME=/bundle/ruby/4.1.0 PATH=/bundle/ruby/4.1.0/bin:$PATH
# Isolate the long C++ build from toolchain consumers and assets.
FROM compiler AS rpc
COPY pins/rpc.sha256 /pins/
ARG GRPC_RUBY_BUILD_PROCS=4
RUN sh /usr/local/bin/install-gems /pins/rpc.sha256 && rm -rf "$GEM_HOME/cache"
FROM rpc AS native
COPY pins/alpine.sha256 /pins/
RUN sh /usr/local/bin/install-gems /pins/alpine.sha256 && rm -rf "$GEM_HOME/cache" && \
    ruby -e 'puts %q{source "https://rubygems.org"}; %w[rake google-protobuf googleapis-common-protos-types grpc pg ffi].each { |n| puts %(gem "#{n}", "= #{Gem::Specification.find_by_name(n).version}") }' > /native.Gemfile

FROM compiler AS bundler
ENV GEM_HOME=/tools
COPY pins/bundler.sha256 /pins/
RUN sh /usr/local/bin/install-gems /pins/bundler.sha256
FROM compiler AS wfb-tools
ENV GEM_HOME=/tools
COPY pins/wfb.sha256 /pins/
RUN sh /usr/local/bin/install-gems /pins/wfb.sha256

FROM slim AS debian-build
RUN apt-get update && apt-get install -y --no-install-recommends build-essential libpq-dev libyaml-dev git curl && rm -rf /var/lib/apt/lists/*
COPY install-gems /usr/local/bin/
ENV GEM_HOME=/bundle/ruby/4.0.0 PATH=/bundle/ruby/4.0.0/bin:$PATH
COPY pins/debian.sha256 pins/common.sha256 /pins/
RUN sh /usr/local/bin/install-gems /pins/debian.sha256 /pins/common.sha256 && rm -rf "$GEM_HOME/cache"
FROM debian-build AS assets
COPY pins/assets.sha256 /pins/
RUN sh /usr/local/bin/install-gems /pins/assets.sha256 && rm -rf "$GEM_HOME/cache"

FROM node-gnu AS package-manager
RUN node -e 'fetch("https://registry.npmjs.org/pnpm/-/pnpm-10.29.3.tgz").then(async r=>{const b=Buffer.from(await r.arrayBuffer()); if(require("crypto").createHash("sha512").update(b).digest("base64")!=="SY4ftMylqgbB3PJhHm+vxQly/+cYmZjECekN50VmREKY/+Q+bNKs3Hdboap8xeCSqLcFTIEbqMV3D4RpPTPS3A==") throw Error("pnpm integrity");require("fs").writeFileSync("/pnpm.tgz",b)})' && \
    mkdir /pnpm && tar xzf /pnpm.tgz --strip-components=1 -C /pnpm

FROM alpine AS rails
COPY --from=node-musl /usr/local/bin/node /usr/local/bin/
COPY --from=package-manager /pnpm /opt/pnpm
RUN ln -s /opt/pnpm/bin/pnpm.cjs /usr/local/bin/pnpm && pnpm --version
ENV BUNDLE_PATH=/bundle GEM_PATH=/bundle/ruby/4.1.0:/usr/local/bundle:/usr/local/lib/ruby/gems/4.1.0
WORKDIR /app
USER 1000:1000
CMD ["ruby", "-v"]

FROM rails AS turtle
COPY --from=bundler /tools /usr/local/bundle
COPY --from=native /bundle /bundle
COPY --from=native /native.Gemfile /native.Gemfile
RUN ruby -rgrpc -rpg -rffi -rgoogle/protobuf -e 'puts GRPC::VERSION'

FROM slim AS rails-slim
COPY --from=node-gnu /usr/local/bin/node /usr/local/bin/
COPY --from=package-manager /pnpm /opt/pnpm
RUN ln -s /opt/pnpm/bin/pnpm.cjs /usr/local/bin/pnpm && pnpm --version
ENV BUNDLE_PATH=/bundle GEM_PATH=/bundle/ruby/4.0.0:/usr/local/bundle:/usr/local/lib/ruby/gems/4.0.0
WORKDIR /app
USER 1000:1000
CMD ["ruby", "-v"]

FROM rails-slim AS rex
COPY --from=bundler /tools /usr/local/bundle
COPY --from=assets /bundle /bundle
RUN ruby -rpg -rsassc -rbootsnap -rpuma -e 'puts PG.library_version'

FROM rails-slim AS wfb
COPY --from=wfb-tools /tools /usr/local/bundle
COPY --from=debian-build /bundle /bundle
RUN ruby -rpg -rpuma -e 'puts PG.library_version'

FROM rails-slim AS n2r
COPY --from=bundler /tools /usr/local/bundle
COPY --from=debian-build /bundle /bundle
RUN ruby -rpg -rpuma -e 'puts PG.library_version'
