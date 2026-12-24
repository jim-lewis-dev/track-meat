#!/usr/bin/python3
"""Install the Track Meat launcher and menu entry for the current user."""

import argparse
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parent
PACKAGES = ("python3-tk", "python3-uno", "libreoffice-calc", "openssl")


def missing_packages():
    if not shutil.which("dpkg-query"):
        raise SystemExit("This installer supports Ubuntu and Debian.")
    missing = []
    for package in PACKAGES:
        query = subprocess.run(
            ["dpkg-query", "-W", "-f=${db:Status-Status}", package],
            capture_output=True, text=True
        )
        if query.returncode or query.stdout.strip() != "installed":
            missing.append(package)
    return missing


def install_dependencies(missing):
    if not missing:
        return
    if os.geteuid() == 0:
        prefix = []
    elif sys.stdin.isatty():
        prefix = ["sudo"]
    elif (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY")) and shutil.which("pkexec"):
        prefix = ["pkexec"]
    else:
        raise SystemExit("Run python3 install.py from a terminal to install " + ", ".join(missing))
    print("Installing " + ", ".join(missing), flush=True)
    apt = [*prefix, "/usr/bin/apt-get"]
    subprocess.run([*apt, "update"], check=True)
    subprocess.run([*apt, "install", "--no-remove", "-y", *missing], check=True)


def write_file(path, content, mode):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            output.write(content.encode("utf-8"))
            output.flush()
            temporary.chmod(mode)
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def desktop_value(value):
    return str(value).replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def desktop_executable(path):
    command = str(path).replace("%", "%%")
    for char in ('\\', '"', '`', '$'):
        command = command.replace(char, '\\' + char)
    return desktop_value('"' + command + '"')


def retire_old_launcher(launcher_dir, entry_dir):
    launcher = launcher_dir / "meat-pilot"
    entry = entry_dir / "meat-pilot.desktop"
    if launcher.is_symlink() or entry.is_symlink() or not (launcher.is_file() and entry.is_file()):
        return
    try:
        script = launcher.read_text(encoding="utf-8").splitlines()
        command = shlex.split(script[1]) if len(script) == 2 and script[0] == "#!/bin/sh" else []
        fields = entry.read_text(encoding="utf-8").splitlines()
    except (OSError, ValueError):
        return
    if (len(command) == 4 and command[:2] == ["exec", "/usr/bin/python3"] and command[3] == "$@"
            and Path(command[2]).parts[-2:] == ("app", "fitness.py")
            and "Name=Meat Pilot" in fields and f"Exec={desktop_executable(launcher)} %f" in fields
            and "StartupWMClass=Meatpilot" in fields):
        entry.unlink()
        launcher.unlink()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--unattended", action="store_true",
                       help="install user launchers without prompting or using sudo")
    modes.add_argument("--verify", action="store_true", help="check the installed files and packages")
    modes.add_argument("--launch", nargs=argparse.REMAINDER, help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    if sys.version_info < (3, 10):
        raise SystemExit("Track Meat requires system Python 3.10 or newer.")
    if os.geteuid() == 0 and os.environ.get("SUDO_USER"):
        raise SystemExit("Run ./install.py as your normal user. It calls sudo for missing packages.")
    for path in (ROOT / "app" / "fitness.py", ROOT / "app" / "track-meat.png"):
        if not path.is_file() or not path.stat().st_size:
            raise SystemExit(f"Missing application file: {path}")
    missing = missing_packages()
    if not (args.verify or args.unattended):
        install_dependencies(missing)
        if missing:
            missing = missing_packages()
    home = Path.home()
    data_home = Path(os.environ.get("XDG_DATA_HOME", ""))
    if not data_home.is_absolute():
        data_home = home / ".local" / "share"

    launcher = home / ".local" / "bin" / "track-meat"
    entry = data_home / "applications" / "track-meat.desktop"
    main_script = shlex.quote(str(ROOT / "app" / "fitness.py"))
    script = f'#!/bin/sh\nexec /usr/bin/python3 {main_script} "$@"\n'
    pending = f'#!/bin/sh\nexec /usr/bin/python3 -EsB {shlex.quote(str(ROOT / "install.py"))} --launch "$@"\n'
    desktop = f"""[Desktop Entry]
Type=Application
Name=Track Meat
Comment=Track fitness tests and explore your score
Exec={desktop_executable(launcher)} %f
Icon={desktop_value(ROOT / "app" / "track-meat.png")}
Terminal=false
Categories=Education;Sports;
Keywords=fitness;training;exercise;
StartupWMClass=Trackmeat
"""
    if args.verify:
        if missing:
            print("Missing system packages: " + ", ".join(missing), file=sys.stderr)
            return 23
        if (not launcher.is_file() or launcher.is_symlink() or not os.access(launcher, os.X_OK)
                or launcher.read_text(encoding="utf-8") != script
                or not entry.is_file() or entry.is_symlink()
                or entry.read_text(encoding="utf-8") != desktop):
            raise SystemExit("Track Meat launcher or desktop entry needs installation.")
        print("Verified Track Meat launcher, desktop entry, icon and packages.")
        return 0
    if args.unattended or args.launch is not None:
        for target, recognized in ((launcher, (script, pending)), (entry, (desktop,))):
            if target.is_symlink() or (target.exists() and
                    (not target.is_file() or target.read_text(encoding="utf-8") not in recognized)):
                raise SystemExit(f"Preserving an unrelated or customized file: {target}")
    write_file(launcher, pending if missing else script, 0o755)
    write_file(entry, desktop, 0o644)
    if missing:
        # A background receiver has no terminal and cannot elevate. The menu item
        # can finish setup in the user's session. Keep the receipt blocked meanwhile.
        print("Open Track Meat once to install " + ", ".join(missing), file=sys.stderr)
        return 23
    retire_old_launcher(launcher.parent, entry.parent)
    if args.launch is not None:
        os.execv("/usr/bin/python3", ["/usr/bin/python3", str(ROOT / "app" / "fitness.py"), *args.launch])
    print(f"Installed Track Meat. Open it from the applications menu or run {shlex.quote(str(launcher))}.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, subprocess.CalledProcessError) as error:
        sys.exit(f"Installation failed: {error}")
