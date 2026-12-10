package dev.dsh.vscodemobile;

import java.io.FilterInputStream;
import java.io.IOException;
import java.io.InputStream;

/**
 * A stream that counts what went through it and reports every so often.
 *
 * <p>First launch unpacks about 1.6 GB into the app's files directory, and the screen
 * said nothing but "正在解包 Linux 运行时…" for the whole of it. On a phone that is slow
 * enough, or full enough to matter, that reads exactly like a hang, and the natural
 * reaction is to kill the app - which throws away everything unpacked so far, because a
 * tree without its marker is wiped on the next start.
 *
 * <p>Deliberately plain Java with no Android types: this logic runs on the JVM in
 * tools/test_extract.sh, where the throttling is actually checked.
 */
final class CountingStream extends FilterInputStream {

    /** Called with the running total at most once per {@code step} bytes. */
    interface Progress {
        void onProgress(long bytes);
    }

    private final long step;
    private final Progress progress;
    private long count;
    private long next;

    CountingStream(InputStream in, long step, Progress progress) {
        super(in);
        this.step = step;
        this.progress = progress;
        this.count = 0;
        this.next = step;
    }

    long count() {
        return count;
    }

    @Override
    public int read() throws IOException {
        int b = super.read();
        if (b >= 0) {
            count++;
            report();
        }
        return b;
    }

    @Override
    public int read(byte[] buf, int off, int len) throws IOException {
        int n = super.read(buf, off, len);
        if (n > 0) {
            count += n;
            report();
        }
        return n;
    }

    @Override
    public long skip(long n) throws IOException {
        long skipped = super.skip(n);
        if (skipped > 0) {
            count += skipped;
            report();
        }
        return skipped;
    }

    @Override
    public boolean markSupported() {
        return false;
    }

    private void report() {
        if (progress == null || step <= 0) {
            return;
        }
        if (count < next) {
            return;
        }
        // Skip ahead rather than firing once per byte missed, so a single large read
        // reports once instead of walking the threshold one step at a time.
        next = count + step;
        progress.onProgress(count);
    }
}
