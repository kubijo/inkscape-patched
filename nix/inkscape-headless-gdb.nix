{
  lib,
  writeShellApplication,
  writeText,
  bash,
  coreutils,
  dbus,
  gdb,
  glib,
  gtk4,
  xvfb-run,
  inkscape-run,
}:
let
  gdbCommands = writeText "inkscape-headless-gdb.gdb" ''
    set pagination off
    set confirm off
    set breakpoint pending on
    set print thread-events off
    set print inferior-events off
    source ${./inkscape-headless-gdb.py}
    break g_log_structured_standard
    commands
    silent
    printf "=== %s\n", message_format
    widget-chain
    bt 25
    continue
    end
  '';
  # No service directories: dbus's stock session.conf would activate the host's portals and AT-SPI launcher,
  # and that launcher's fixed socket path is the user's own, which it deletes when the private bus exits.
  busConfig = writeText "inkscape-headless-gdb-bus.conf" ''
    <!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
     "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
    <busconfig>
      <type>session</type>
      <listen>unix:tmpdir=/tmp</listen>
      <auth>EXTERNAL</auth>
      <policy context="default">
        <allow send_destination="*" eavesdrop="true"/>
        <allow eavesdrop="true"/>
        <allow own="*"/>
      </policy>
    </busconfig>
  '';
in
# Runs a build headless under gdb and prints a backtrace for every GLib/GTK log message.
writeShellApplication {
  name = "inkscape-headless-gdb";
  runtimeInputs = [
    coreutils
    dbus
    gdb
    xvfb-run
  ];
  text = ''
    usage() {
      echo "usage: inkscape-headless-gdb -b BINARY [-s SECONDS] [-x GDB_SCRIPT]... [--] [INKSCAPE_ARGS...]" >&2
      exit 2
    }
    binary=
    seconds=60
    extra=()
    while getopts b:s:x: opt; do
      case $opt in
        b) binary=$OPTARG ;;
        s) seconds=$OPTARG ;;
        x) extra+=(-x "$(realpath "$OPTARG")") ;;
        *) usage ;;
      esac
    done
    shift $((OPTIND - 1))
    [[ -n $binary ]] || usage

    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    # A copy keeps the user's startup path without writing to their preferences.
    profile=''${XDG_CONFIG_HOME:-$HOME/.config}/inkscape
    if [[ -d $profile ]]; then
      cp -r "$profile" "$work/profile"
    fi
    export INKSCAPE_PROFILE_DIR=$work/profile

    unset WAYLAND_DISPLAY
    export GDK_BACKEND=x11
    export GSK_RENDERER=cairo
    export GTK_A11Y=none
    # GLib and GTK frame arguments, which widget-chain reads.
    export NIX_DEBUG_INFO_DIRS=${glib.debug}/lib/debug:${gtk4.debug}/lib/debug

    # Inkscape is a single-instance GApplication: on the user's session bus it would hand off to a running window.
    # gdb cannot load a shell script as its program, so it runs inkscape-run through bash and follows the exec.
    status=0
    dbus-run-session --config-file=${busConfig} -- \
      xvfb-run -a -s '-screen 0 1920x1080x24' \
      timeout --kill-after=10 "$seconds" \
      gdb -q -batch -x ${gdbCommands} "''${extra[@]}" -ex run --args ${lib.getExe bash} ${lib.getExe inkscape-run} "$binary" "$@" \
      || status=$?
    # timeout exits 124 when the run reaches the deadline, which is the normal end.
    (( status == 0 || status == 124 ))
  '';
}
