package dev.dsh.vscodemobile;

import java.util.Map;

/**
 * The environment a Linux guest gets when it is launched from an Android app process.
 *
 * <p>Kept free of Android imports on purpose: the policy is easy to get wrong and
 * hard to observe, so it is checked on a plain JVM by tools/test_guestenv.sh.
 *
 * <p>Why this exists at all: a ProcessBuilder inherits the app's environment, and an
 * app process carries variables that only mean something on Android. The one that
 * actually broke a shipped feature - Python's platformdirs selects its Android
 * backend exactly when ANDROID_DATA is /data and ANDROID_ROOT is /system, both true
 * in an app process, and that backend then asks jnius for the app folder, which the
 * guest does not have, so every `pip` invocation died with "Cannot find path to
 * android app folder" before it printed a version. Without that pair the library
 * picks its Unix backend, which is what a Linux guest is.
 *
 * <p>LD_PRELOAD is dropped because carrying the app's preload into foreign binaries
 * is a crash waiting to happen, and PATH is replaced because the Android default
 * points at /system/bin, which can shadow guest binaries with same-named ones.
 */
final class GuestEnv {

    /** Everything the Android process sets that a Linux userspace must not inherit. */
    static final String[] ANDROID_ONLY = {
            "ANDROID_DATA", "ANDROID_ROOT", "ANDROID_ART_ROOT", "ANDROID_I18N_ROOT",
            "ANDROID_TZDATA_ROOT", "ANDROID_STORAGE", "EXTERNAL_STORAGE",
            "ASEC_MOUNTPOINT", "BOOTCLASSPATH", "DEX2OATBOOTCLASSPATH", "LD_PRELOAD",
    };

    /** A plain Linux search path; the guest has no /system/bin of its own. */
    static final String PATH =
            "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin";

    private GuestEnv() {
    }

    /**
     * Rewrite {@code env} in place so it describes the guest rather than the app.
     *
     * @param env        mutable environment of the process about to be started
     * @param prootTmp   scratch directory proot may use (must exist)
     * @param nativeDir  directory holding libprootloader.so and the proot binary
     */
    static void apply(Map<String, String> env, String prootTmp, String nativeDir) {
        for (String name : ANDROID_ONLY) {
            env.remove(name);
        }
        env.put("PROOT_TMP_DIR", prootTmp);
        env.put("PROOT_LOADER", nativeDir + "/libprootloader.so");
        env.put("LD_LIBRARY_PATH", nativeDir);
        env.put("PROOT_NO_SECCOMP", "1");
        env.put("HOME", "/root");
        env.put("TMPDIR", "/tmp");
        env.put("LANG", "C.UTF-8");
        env.put("PATH", PATH);
    }
}