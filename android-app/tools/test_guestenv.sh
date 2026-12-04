#!/usr/bin/env bash
# Check the guest environment policy on a JVM. GuestEnv.java has no Android imports
# for exactly this reason: the policy decides whether a Linux userspace sees Android
# variables, and a wrong answer there is invisible until something like pip breaks
# on a device. Historically it did break - see known-issues row 37.
set -u
export LANG=C.UTF-8 LC_ALL=C.UTF-8

APP="${1:-android-app}"
SRC="$APP/src/main/java/dev/dsh/vscodemobile/GuestEnv.java"
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT

FAIL=0
ok()  { printf 'ok    %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; FAIL=1; }

[ -f "$SRC" ] || { bad "missing $SRC"; exit 1; }

mkdir -p "$W/src/dev/dsh/vscodemobile"
cp "$SRC" "$W/src/dev/dsh/vscodemobile/GuestEnv.java"

cat > "$W/src/dev/dsh/vscodemobile/GuestEnvTest.java" <<'JAVA'
package dev.dsh.vscodemobile;

import java.util.LinkedHashMap;
import java.util.Map;

public final class GuestEnvTest {
    private static int failures = 0;

    private static void check(String what, Object got, Object want) {
        boolean ok = want == null ? got == null : want.equals(got);
        System.out.println((ok ? "ok    " : "FAIL  ") + what
                + (ok ? "" : "  got=" + got + " want=" + want));
        if (!ok) {
            failures++;
        }
    }

    /** What an Android app process actually carries, as far as the guest cares. */
    private static Map<String, String> appEnv() {
        Map<String, String> env = new LinkedHashMap<String, String>();
        env.put("ANDROID_DATA", "/data");
        env.put("ANDROID_ROOT", "/system");
        env.put("ANDROID_ART_ROOT", "/apex/com.android.art");
        env.put("ANDROID_I18N_ROOT", "/apex/com.android.i18n");
        env.put("ANDROID_TZDATA_ROOT", "/apex/com.android.tzdata");
        env.put("ANDROID_STORAGE", "/storage");
        env.put("EXTERNAL_STORAGE", "/sdcard");
        env.put("ASEC_MOUNTPOINT", "/mnt/asec");
        env.put("BOOTCLASSPATH", "/system/framework/core.jar");
        env.put("DEX2OATBOOTCLASSPATH", "/system/framework/core.jar");
        env.put("LD_PRELOAD", "/system/lib64/libfoo.so");
        env.put("PATH", "/sbin:/system/sbin:/system/bin:/system/xbin");
        env.put("KEEP_ME", "yes");
        return env;
    }

    public static void main(String[] args) {
        // The pair that selects platformdirs' Android backend - the bug this exists for.
        for (String name : new String[] {"ANDROID_DATA", "ANDROID_ROOT"}) {
            Map<String, String> env = appEnv();
            GuestEnv.apply(env, "/tmp/proot", "/native/lib");
            check(name + " is gone", env.get(name), null);
        }

        // Everything else Android-shaped must go too, and LD_PRELOAD is the dangerous one.
        for (String name : GuestEnv.ANDROID_ONLY) {
            Map<String, String> env = appEnv();
            GuestEnv.apply(env, "/tmp/proot", "/native/lib");
            check(name + " is gone", env.get(name), null);
        }
        check("LD_PRELOAD listed", Boolean.valueOf(contains(GuestEnv.ANDROID_ONLY, "LD_PRELOAD")),
                Boolean.TRUE);

        // PATH must stop pointing at /system/bin, or guest binaries get shadowed.
        Map<String, String> env = appEnv();
        GuestEnv.apply(env, "/tmp/proot", "/native/lib");
        check("PATH is the Linux default", env.get("PATH"), GuestEnv.PATH);
        check("PATH does not mention /system",
                Boolean.valueOf(env.get("PATH").indexOf("/system") < 0), Boolean.TRUE);
        check("PATH starts with /usr/local/sbin",
                Boolean.valueOf(env.get("PATH").startsWith("/usr/local/sbin")), Boolean.TRUE);

        // proot needs its own variables, and the guest needs a sane home and tmp.
        check("PROOT_NO_SECCOMP", env.get("PROOT_NO_SECCOMP"), "1");
        check("PROOT_TMP_DIR", env.get("PROOT_TMP_DIR"), "/tmp/proot");
        check("PROOT_LOADER", env.get("PROOT_LOADER"), "/native/lib/libprootloader.so");
        check("LD_LIBRARY_PATH", env.get("LD_LIBRARY_PATH"), "/native/lib");
        check("HOME", env.get("HOME"), "/root");
        check("TMPDIR", env.get("TMPDIR"), "/tmp");
        check("LANG", env.get("LANG"), "C.UTF-8");

        // Unrelated variables are not touched; the policy removes, it does not wipe.
        check("unrelated variable survives", env.get("KEEP_ME"), "yes");

        // Applying twice must be stable (both launch sites call it, and a retry is cheap).
        GuestEnv.apply(env, "/tmp/proot", "/native/lib");
        check("idempotent PATH", env.get("PATH"), GuestEnv.PATH);
        check("idempotent PROOT_LOADER", env.get("PROOT_LOADER"), "/native/lib/libprootloader.so");

        System.out.println(failures == 0 ? "GUESTENV_OK" : "GUESTENV_FAILED " + failures);
        System.exit(failures == 0 ? 0 : 1);
    }

    private static boolean contains(String[] names, String want) {
        for (String name : names) {
            if (want.equals(name)) {
                return true;
            }
        }
        return false;
    }
}
JAVA

javac -encoding UTF-8 -d "$W/out" "$W/src/dev/dsh/vscodemobile/GuestEnv.java" \
      "$W/src/dev/dsh/vscodemobile/GuestEnvTest.java" 2>&1 | head -20

java -cp "$W/out" dev.dsh.vscodemobile.GuestEnvTest 2>&1 | tail -32