package com.mkpos.mkpos_mobile;

import java.nio.charset.StandardCharsets;
import org.junit.Test;
import static org.junit.Assert.*;

public class LabelEncoderTest {
    @Test public void encodesInkAndBandOffsetByLanguage() {
        int black = 0xff000000, white = 0xffffffff;
        int[] pixels = {black,white,white,white,white,white,white,black};
        assertArrayEquals(new byte[]{0x7e}, LabelEncoder.band("tspl", pixels, 1, 1, 0));
        assertEquals("^FO0,24^GFA,1,1,1,81^FS",
            new String(LabelEncoder.band("zpl", pixels, 1, 1, 24), StandardCharsets.US_ASCII));
        assertArrayEquals(new byte[]{29,118,48,0,1,0,1,0,(byte)0x81},
            LabelEncoder.band("escpos", pixels, 1, 1, 0));
    }
}
