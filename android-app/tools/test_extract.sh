#!/usr/bin/env bash
# Regression test for TarGz: the extractor that aborted every first launch with
#   java.io.IOException: escape etc/alternatives/pager
# because it validated paths with getCanonicalPath(), which resolves symlinks.
#
# Runs the real TarGz class on the JVM against the real shipped tarballs and
# compares the result with GNU tar. android.jar's android.system.Os.symlink is a
# throwing stub on a JVM, so this also exercises the Files.createSymbolicLink
# fallback path.
#
# Usage: tools/test_extract.sh [path/to/android-app]
set -u
export LANG=C.UTF-8 LC_ALL=C.UTF-8

APP="${1:-android-app}"
SRC="$APP/src/main/java/dev/dsh/vscodemobile/TarGz.java"
RT="$APP/assets/runtime"
PLATFORM="${PLATFORM:-/root/android-sdk/platforms/android-34/android.jar}"
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT

FAIL=0
say() { printf '%s\n' "$*"; }
ok()  { printf 'ok    %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; FAIL=1; }

[ -f "$SRC" ] || { bad "missing $SRC"; exit 1; }
[ -f "$PLATFORM" ] || { bad "missing $PLATFORM"; exit 1; }
# javac mangles this project's space+CJK path, so compile from an ASCII copy.
cp "$SRC" "$W/TarGz.java"
javac -encoding UTF-8 -cp "$PLATFORM" -d "$W/out" "$W/TarGz.java" || { bad "javac"; exit 1; }
ok "compiled TarGz"

CP="$W/out:$PLATFORM"
run() { java -cp "$CP" dev.dsh.vscodemobile.TarGz "$1" "$2"; }

for t in rootfs vscode; do
  tgz="$RT/$t.tar.gz"
  [ -f "$tgz" ] || { bad "missing $tgz"; continue; }

  rm -rf "$W/a" "$W/b"; mkdir -p "$W/a" "$W/b"
  # 1. fresh extraction must not throw
  if out="$(run "$tgz" "$W/a" 2>&1)"; then ok "$t: fresh extract $out"; else bad "$t: fresh extract threw: $out"; fi
  # 2. re-extraction over the populated tree must not throw either; this is the
  #    case that aborted on device because the links already existed.
  if out="$(run "$tgz" "$W/a" 2>&1)"; then ok "$t: re-extract over existing tree $out"; else bad "$t: re-extract threw: $out"; fi
  # 3. compare with GNU tar
  tar xzf "$tgz" -C "$W/b" 2>/dev/null
  a_files=$(find "$W/a" -mindepth 1 | wc -l)
  b_files=$(find "$W/b" -mindepth 1 | wc -l)
  a_links=$(find "$W/a" -type l | wc -l)
  b_links=$(find "$W/b" -type l | wc -l)
  say "      entries ours=$a_files tar=$b_files  symlinks ours=$a_links tar=$b_links"
  if [ "$a_links" -eq "$b_links" ]; then ok "$t: symlink count matches tar"; else bad "$t: symlink count differs"; fi
  # Hardlinks are materialised as copies by TarGz, so allow a small delta.
  delta=$(( a_files - b_files )); [ "$delta" -lt 0 ] && delta=$(( -delta ))
  if [ "$delta" -le 5 ]; then ok "$t: entry count within tolerance ($delta)"; else bad "$t: entry count differs by $delta"; fi
done

# 3b. The hardlink fix: rootfs has exactly one hardlink (usr/bin/gunzip ->
#     usr/bin/gzip). A hardlink cannot be created through the framework, so TarGz
#     materialises it as a copy and must carry the execute bit over explicitly.
#     Without that it landed as 0644 and every gzip/gunzip call in the guest died
#     with Permission denied - invisible to the count and symlink checks above.
rm -rf "$W/h"; mkdir -p "$W/h"
run "$RT/rootfs.tar.gz" "$W/h" >/dev/null 2>&1
for f in usr/bin/gunzip usr/bin/gzip; do
  if [ -x "$W/h/$f" ]; then ok "$f is executable"; else bad "$f is not executable"; fi
done

# 3b2. MainActivity.guestUserlandLooksComplete() probes a fixed list of paths to
#      decide whether an already-unpacked rootfs is usable, because the rootfs is
#      extracted only once and an install made by an older build can be missing
#      them. Every path in that list has to exist in the archive, or the probe
#      reports a healthy tree as broken and re-extracts it on every launch.
for f in bin/sh usr/bin/sh usr/bin/dash usr/bin/bash usr/bin/env usr/bin/git \
         usr/bin/python3 usr/bin/perl usr/lib etc/passwd etc/group; do
  if [ -e "$W/h/$f" ]; then ok "rootfs userland probe path $f exists"; else bad "rootfs userland probe path $f is missing"; fi
done

# 3b3. The repair path re-extracts the archive over the live tree instead of wiping
#      it, so it must restore what is missing without deleting anything the archive
#      does not carry (that is where the user's dotfiles, workspace and extensions
#      live). Simulate the exact broken state seen on device: usr/bin/sh gone, plus
#      a user file under root/ that must survive. Uses its own tree so the entry
#      count pinned below still sees a clean extract.
rm -rf "$W/h2"; mkdir -p "$W/h2"
run "$RT/rootfs.tar.gz" "$W/h2" >/dev/null 2>&1
rm -f "$W/h2/usr/bin/sh"
printf 'keep me\n' > "$W/h2/root/.vscode-server-userfile"
run "$RT/rootfs.tar.gz" "$W/h2" >/dev/null 2>&1
if [ -e "$W/h2/usr/bin/sh" ]; then ok "repair re-extract restored usr/bin/sh"; else bad "repair did not restore usr/bin/sh"; fi
if [ "$(cat "$W/h2/root/.vscode-server-userfile" 2>/dev/null)" = "keep me" ]; then ok "repair left the user file under root/ alone"; else bad "repair destroyed a user file"; fi
rm -rf "$W/h2"

# 3c. The VS Code tree ships its own node and the code-server wrapper; both must
#     come out executable or the first launch cannot start the server at all.
rm -rf "$W/v"; mkdir -p "$W/v"
run "$RT/vscode.tar.gz" "$W/v" >/dev/null 2>&1
for f in vscode/node vscode/bin/code-server; do
  if [ -x "$W/v/$f" ]; then ok "$f is executable"; else bad "$f is not executable"; fi
done

# 3d. The Android font fallback lives in the shipped workbench.css. A repack that
#     drops or overwrites that file silently brings the CJK boxes back.
css="$W/v/vscode/out/vs/code/browser/workbench/workbench.css"
if [ -f "$css" ]; then
  hits="$(grep -c 'sans-serif!important' "$css" || true)"
  if [ "$hits" -ge 3 ]; then ok "workbench.css carries the font patch ($hits hits)"; else bad "workbench.css patch missing ($hits hits)"; fi
else
  bad "workbench.css missing from the tree"
fi

# 3e. Pin the exact entry counts so a repack that loses files is caught rather
#     than absorbed by the tolerance above. GNU tar reports one fewer for rootfs
#     because it keeps the hardlink as a link, not a second file.
if [ "$(find "$W/h" -mindepth 1 | wc -l)" -eq 7333 ]; then ok "rootfs entry count is 7333"; else bad "rootfs entry count drifted"; fi
if [ "$(find "$W/v" -mindepth 1 | wc -l)" -eq 4718 ]; then ok "vscode entry count is 4718"; else bad "vscode entry count drifted"; fi

# 3e2. The zh-CN message table must ship inside the payload and be indexed for the
#      1.144 key space. The server asks for it at
#      out/nls/<commit>/<version>/<locale>/nls.messages.js once product.json's
#      nlsCoreBaseUrl points at this tree; when that file is missing the server
#      falls back to the language-pack path and the workbench renders literals like
#      "重复的 {0}" because the pack's index space does not match the bundle's.
NLSZH="$W/v/vscode/out/nls/2c33b50b16c472efe58357d1d2a8a5414bc23fbf/1.144.0/zh-cn/nls.messages.js"
if [ -f "$NLSZH" ]; then
  ok "zh-CN nls table is in the payload"
  nlszh_count="$(python3 -c 'import json,sys
s=open(sys.argv[1],encoding="utf-8").read()
a=json.loads(s[s.find("["):s.rfind("]")+1])
print(len(a))' "$NLSZH" 2>/dev/null)"
  if [ "$nlszh_count" = "25233" ]; then ok "zh-CN nls table has 25233 entries"; else bad "zh-CN nls entry count is '$nlszh_count', want 25233"; fi
  # One real placeholder message and one plain one, at the indices the workbench
  # bundle actually passes; if these are wrong the UI shows {0}/{1}/{2} verbatim.
  if python3 -c 'import json,sys
s=open(sys.argv[1],encoding="utf-8").read()
a=json.loads(s[s.find("["):s.rfind("]")+1])
assert a[13396]=="下一提示", a[13396]
assert a[14601]=="扩展 ‘{0}’ {1} 条目 ‘{2}’ 在扩展外部解析。", a[14601]
' "$NLSZH"; then ok "zh-CN nls indices 13396/14601 are translated"; else bad "zh-CN nls index mismatch"; fi
  # The index space has to be the 1.144 one *and* every slot has to keep the
  # English slot's placeholder shape. A translation copied from another VS Code
  # version can be in the right slot while carrying {1} where the bundle passes
  # one argument, which renders as a stray literal; this compares token sets
  # position by position against the shipped English table.
  if python3 -c 'import json,re,sys
s=open(sys.argv[1],encoding="utf-8").read()
zh=json.loads(s[s.find("["):s.rfind("]")+1])
en=json.load(open(sys.argv[2],encoding="utf-8"))
assert len(zh)==len(en), (len(zh),len(en))
ph=lambda x:frozenset(re.findall(r"\{\d+\}",x))
bad=[i for i in range(len(en)) if ph(zh[i])!=ph(en[i])]
assert not bad, (len(bad),bad[:5])
' "$NLSZH" "$W/v/vscode/out/nls.messages.json"; then ok "zh-CN nls placeholder shape matches the English table slot by slot"; else bad "zh-CN nls placeholder shape drifted"; fi
else
  bad "zh-CN nls table is missing from the payload"
fi
if grep -q '"nlsCoreBaseUrl":"/stable-' "$W/v/vscode/product.json"; then ok "product.json points nlsCoreBaseUrl at the local tree"; else bad "product.json nlsCoreBaseUrl is not local"; fi

# 3f. The integrated terminal is not simulated: it asks node-pty, a native module,
#     for a real PTY. An ABI or glibc mismatch there makes the terminal panel fail
#     the moment it is opened, so spawn one from the shipped tree and require both
#     a PTY device and shell output back. Loading the module is not enough - the
#     failure mode is inside pty.spawn().
ptyout="$(cd "$W/v/vscode" && LANG=C.UTF-8 LC_ALL=C.UTF-8 timeout 60 ./node -e '
const p=require("./node_modules/node-pty");
const t=p.spawn("/bin/sh",["-c","tty; echo PTY_OK"],{name:"xterm-color",cols:80,rows:24,cwd:process.cwd(),env:process.env});
let o="";
t.onData(function(d){o+=d});
t.onExit(function(){console.log(o);process.exit(0)});
setTimeout(function(){console.log(o);process.exit(2)},20000);
' 2>/dev/null || echo FAILED)"
case "$ptyout" in
  *"/dev/pts/"*"PTY_OK"*) ok "node-pty allocates a real PTY and returns shell output" ;;
  *) bad "node-pty did not produce a PTY ($(echo "$ptyout" | tr '\n' ' ' | cut -c1-80))" ;;
esac

# 3g. Source control is the one headline feature that used to need a manual
#     `apt install git` inside the guest. The rootfs now carries git and its
#     dependency closure, so prove it runs out of the tree that the app's own
#     extractor produced - not out of a tree this script unpacked with tar, which
#     would leave the Java extractor's handling of ~3800 new entries untested.
if [ -x "$W/h/usr/bin/git" ]; then
  gv="$(cd "$W/h" && timeout 120 ./lib/ld-linux-aarch64.so.1 --library-path ./lib/aarch64-linux-gnu:./usr/lib/aarch64-linux-gnu ./usr/bin/git --version 2>/dev/null)"
  case "$gv" in
    "git version "*) ok "guest git runs from the extracted tree ($gv)" ;;
    *) bad "guest git did not run ($(echo "$gv" | head -c 60))" ;;
  esac
else
  bad "usr/bin/git missing from the rootfs payload"
fi

# 3h. python3 ships in the payload too, because the Python extension is useless
#     without an interpreter and a clean device must not need apt first. Import
#     the modules a real interpreter discovery touches (ssl and sqlite3 are the
#     ones that used to be dropped from the payload, see known-issues row 34),
#     and check pip is importable so virtualenvs can be built offline.
if [ -x "$W/h/usr/bin/python3" ]; then
  pv="$(cd "$W/h" && timeout 180 ./lib/ld-linux-aarch64.so.1 --library-path ./usr/lib/aarch64-linux-gnu:./lib/aarch64-linux-gnu ./usr/bin/python3 -c 'import sys,sqlite3,ssl,ctypes; print(sys.version.split()[0])' 2>&1 | tail -1)"
  case "$pv" in
    3.10.*) ok "guest python3 runs from the extracted tree ($pv)" ;;
    *) bad "guest python3 did not run ($(echo "$pv" | head -c 70))" ;;
  esac
  # The app process is an Android process, so it has ANDROID_DATA=/data and
  # ANDROID_ROOT=/system in its environment, and those two variables are what
  # make a Linux python pick platformdirs' Android backend, which fails with
  # "Cannot find path to android app folder" because jnius is absent. The app
  # now strips them before launching the guest, so run pip exactly that way -
  # with the pair removed - which is what the device will see.
  mv="$(cd "$W/h" && timeout 180 env -u ANDROID_DATA -u ANDROID_ROOT ./lib/ld-linux-aarch64.so.1 --library-path ./usr/lib/aarch64-linux-gnu:./lib/aarch64-linux-gnu ./usr/bin/python3 -m pip --version 2>&1 | tail -1)"
  case "$mv" in
    pip*) ok "guest pip is importable (with the Android env pair stripped)" ;;
    *) bad "guest pip is not importable ($(echo "$mv" | head -c 70))" ;;
  esac
else
  bad "usr/bin/python3 missing from the rootfs payload"
fi

# 3i. Resolve every DT_NEEDED of every shipped ELF strictly inside the payload.
#     This is the assertion that would have caught the 1.0.22-l defect: the
#     runtime checks above run guest binaries through the guest loader while the
#     process still sees the host filesystem, so a missing /lib/*.so is silently
#     satisfied by the host. Here nothing outside the payload counts.
if python3 "$APP/tools/check_elf_deps.py" "$W/h" "$W/v" >/tmp/elfdeps.$$ 2>&1; then
  ok "elf deps: $(sed -n '1p' /tmp/elfdeps.$$), closure complete"
else
  bad "elf deps: $(sed -n '1,4p' /tmp/elfdeps.$$ | tr '\n' ' ')"
fi
rm -f /tmp/elfdeps.$$

# 3j. git's perl helpers (git add -p, git send-email, the contrib scripts) need
#     Error.pm from liberror-perl plus core modules like lib.pm. They cannot be
#     *run* here: this container has no ptrace and no user namespaces, so proot
#     and chroot both refuse, and the guest loader trick makes perl read the
#     host's /usr/lib (which carries a different perl version). Assert presence
#     against the module paths baked into the payload's perl instead.
for m in usr/share/perl5/Error.pm usr/lib/aarch64-linux-gnu/perl-base/lib.pm usr/share/perl5/Git.pm; do
  if [ -f "$W/h/$m" ]; then ok "perl module present: $m"; else bad "perl module missing: $m"; fi
done

# 4. the exact entry that used to abort must be a working absolute symlink.
#    Its own extraction dir is needed: $W/a holds the last tarball of the loop.
rm -rf "$W/c"; mkdir -p "$W/c"
run "$RT/rootfs.tar.gz" "$W/c" >/dev/null 2>&1
if [ -L "$W/c/etc/alternatives/pager" ]; then
  ok "etc/alternatives/pager -> $(readlink "$W/c/etc/alternatives/pager")"
else
  bad "etc/alternatives/pager is not a symlink"
fi

# 5. wipe() must delete a tree containing symlinks without following them
rm -rf "$W/w"; mkdir -p "$W/w/d"
ln -s /etc "$W/w/d/escape"
ln -s ../d "$W/w/d/loop"
cat > "$W/Wipe.java" <<'EOF'
package dev.dsh.vscodemobile;
public class Wipe { public static void main(String[] a) { TarGz.wipe(new java.io.File(a[0])); } }
EOF
cp "$SRC" "$W/TarGz.java"
javac -encoding UTF-8 -cp "$PLATFORM" -d "$W/out2" "$W/TarGz.java" "$W/Wipe.java" || bad "javac wipe harness"
java -cp "$W/out2:$PLATFORM" dev.dsh.vscodemobile.Wipe "$W/w" || bad "wipe threw"
[ -e "$W/w" ] && bad "wipe left the tree in place" || ok "wipe removed a tree with symlink loop"
[ -d /etc ] && ok "/etc survived wipe (no symlink follow)" || bad "/etc disappeared: wipe followed a symlink"

# 4. CountingStream: the progress numbers shown during the first unpack ---------
# A wrong count here means the status line lies about progress, which is the exact
# thing that makes a slow unpack look like a hang.
CS="$APP/src/main/java/dev/dsh/vscodemobile/CountingStream.java"
if [ -f "$CS" ]; then
  mkdir -p "$W/cs"
  cp "$CS" "$W/cs/CountingStream.java"
  cat > "$W/cs/CountingHarness.java" <<'JAVA'
package dev.dsh.vscodemobile;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;

public class CountingHarness {
    static int fails = 0;

    static void check(String what, boolean cond) {
        if (cond) {
            System.out.println("ok    " + what);
        } else {
            System.out.println("FAIL  " + what);
            fails++;
        }
    }

    /** A stream that hands out `total` bytes in chunks of `chunk`, then EOF. */
    static InputStream fixed(final long total, final int chunk) {
        return new InputStream() {
            long left = total;
            public int read() {
                if (left <= 0) return -1;
                left--;
                return 7;
            }
            public int read(byte[] b, int off, int len) {
                if (left <= 0) return -1;
                int n = (int) Math.min(Math.min(len, chunk), left);
                for (int i = 0; i < n; i++) b[off + i] = 7;
                left -= n;
                return n;
            }
            public long skip(long n) {
                long s = Math.min(n, left);
                left -= s;
                return s;
            }
        };
    }

    public static void main(String[] a) throws IOException {
        // 200 MB in 8 KB reads, reporting every 64 MB: 64, 128, 192 -> three reports.
        final long[] seen = new long[8];
        final int[] n = new int[1];
        CountingStream cs = new CountingStream(fixed(200L * 1024 * 1024, 8192),
                64L * 1024 * 1024, new CountingStream.Progress() {
                    public void onProgress(long bytes) {
                        if (n[0] < seen.length) seen[n[0]] = bytes;
                        n[0]++;
                    }
                });
        byte[] buf = new byte[8192];
        long total = 0;
        int r;
        while ((r = cs.read(buf, 0, buf.length)) != -1) {
            total += r;
        }
        check("CountedStream read all 200 MB", total == 200L * 1024 * 1024);
        check("count matches bytes delivered", cs.count() == total);
        check("three progress reports fired", n[0] == 3);
        check("first report at 64 MB", seen[0] == 64L * 1024 * 1024);
        check("second report at 128 MB", seen[1] == 128L * 1024 * 1024);
        check("third report at 192 MB", seen[2] == 192L * 1024 * 1024);

        // Single-byte path must count too, and must not fire on EOF.
        CountingStream one = new CountingStream(fixed(10, 1), 4, null);
        for (int i = 0; i < 20; i++) {
            one.read();
        }
        check("single-byte reads counted once each, EOF not counted", one.count() == 10);

        // A read straddling the threshold must report once, not once per step.
        final int[] straddles = new int[1];
        CountingStream big = new CountingStream(fixed(300, 300),
                64, new CountingStream.Progress() {
                    public void onProgress(long b) {
                        straddles[0]++;
                    }
                });
        big.read(new byte[300], 0, 300);
        check("one large read reports once", straddles[0] == 1);

        // skip() counts as delivered bytes: tar skips padding this way.
        CountingStream sk = new CountingStream(fixed(1000, 10), 0, null);
        long s1 = sk.skip(400);
        check("skip counted", s1 == 400 && sk.count() == 400);

        if (fails > 0) {
            System.exit(1);
        }
    }
}
JAVA
  javac -encoding UTF-8 -d "$W/csout" "$W/cs/CountingStream.java" "$W/cs/CountingHarness.java" 2>/dev/null \
    && java -cp "$W/csout" dev.dsh.vscodemobile.CountingHarness \
    && ok "CountingStream progress logic" \
    || bad "CountingStream harness failed"
else
  bad "missing CountingStream.java"
fi

if [ "$FAIL" -eq 0 ]; then say "EXTRACT_OK"; else say "EXTRACT_FAILED"; exit 1; fi