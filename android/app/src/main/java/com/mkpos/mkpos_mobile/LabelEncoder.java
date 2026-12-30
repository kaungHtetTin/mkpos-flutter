package com.mkpos.mkpos_mobile;

import java.nio.charset.StandardCharsets;

final class LabelEncoder {
    private static final String HEX = "0123456789ABCDEF";

    static byte[] band(String language, int[] pixels, int stride, int rows, int y) {
        if (language.equals("escpos")) return EscPosEncoder.stripe(pixels, stride * 8, rows);
        byte[] data = EscPosEncoder.raster(pixels, stride * 8, rows);
        if (language.equals("tspl")) {
            // TSPL BITMAP overwrite uses zero for ink.
            for (int i = 0; i < data.length; i++) data[i] = (byte) ~data[i];
            return data;
        }
        if (!language.equals("zpl")) throw new IllegalArgumentException("Unknown printer language");
        StringBuilder field = new StringBuilder("^FO0," + y + "^GFA," + data.length + "," + data.length + "," + stride + ",");
        for (byte b : data) field.append(HEX.charAt((b & 255) >> 4)).append(HEX.charAt(b & 15));
        return field.append("^FS").toString().getBytes(StandardCharsets.US_ASCII);
    }
}
