#!/bin/sh
set -eu
profile=$1
image=$2
case "$profile" in
  rails|turtle) ruby_version=4.1.0 ;;
  rails-slim|rex|wfb|n2r) ruby_version=4.0.10 ;;
  *) exit 2 ;;
esac
docker run --pull never --rm --network none --read-only --tmpfs /tmp:rw,nosuid,nodev,size=96m \
  --cap-drop ALL --security-opt no-new-privileges -e HOME=/tmp -e PROFILE="$profile" \
  -e EXPECTED_RUBY="$ruby_version" "$image" sh -ec '
    test "$(id -u)" -ne 0
    test ! -w /bundle || exit 1
    for tool in gcc g++ make git; do if command -v "$tool"; then exit 1; fi; done
    node -e "process.exit(process.versions.node.split(\".\")[0] === \"24\" ? 0 : 1)"
    test "$(pnpm --version)" = 10.29.3
    ruby -e "abort unless RUBY_VERSION == ENV.fetch(:EXPECTED_RUBY.to_s)"
    case "$PROFILE" in
      rails|rails-slim) bundle --version ;;
      *)
        pin=4.0.20
        if [ "$PROFILE" = wfb ]; then pin=4.0.10; fi
        bundle "_${pin}_" --version
        ruby -rpg -rffi -e "abort unless PG.library_version > 0 && FFI::Pointer.size > 0"
        ;;
    esac
    case "$PROFILE" in
      rex|n2r|wfb) ruby -rpuma -rnio -e "NIO::Selector.new.close" ;;
      turtle) ruby -rgrpc -rgoogle/protobuf -e "abort unless GRPC::VERSION == %q[1.86.0]; GRPC::Core::Channel.new(%q[localhost:1], {}, :this_channel_is_insecure).close" ;;
    esac
    if [ "$PROFILE" = rex ]; then ruby -rsassc -rbootsnap -e "abort unless SassC::Engine.new(%q[a {color:red}]).render.include?(%q[red])"; fi
  '
