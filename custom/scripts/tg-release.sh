case "${1:-}" in
  -h | --help)
    cat <<EOF
Usage: $PROG [tg-build options]

Runs tg-doctor, then tg-build with the options you give, then tg-publish.
EOF
    exit 0
    ;;
esac

tg-doctor
tg-build "$@"
tg-publish
