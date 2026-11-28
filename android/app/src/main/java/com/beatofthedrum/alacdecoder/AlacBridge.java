package com.beatofthedrum.alacdecoder;

/**
 * The decoder's classes are package private, so this bridge sits in the same
 * package and hands our Kotlin code the two calls worth having: set up from the
 * file's 24 byte cookie, then decode one packet at a time.
 */
public final class AlacBridge {
    private final AlacFile file;

    public AlacBridge(int bitsPerSample, int channels) {
        file = AlacDecodeUtils.create_alac(bitsPerSample, channels);
    }

    /** [cookie] is the cookie's bytes, one per int, exactly as the decoder expects them. */
    public void setup(int[] cookie) {
        AlacDecodeUtils.alac_set_info(file, cookie);
    }

    /** Decodes one packet into [out]; returns the number of sample frames. */
    public int decode(byte[] packet, int[] out) {
        return AlacDecodeUtils.decode_frame(file, packet, out, out.length);
    }
}
