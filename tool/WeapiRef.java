import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.util.Base64;

import javax.crypto.Cipher;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;

/** Produces one fixed weapi vector so the Dart port can be compared byte for byte. */
public final class WeapiRef {
    private static final String IV = "0102030405060708";
    private static final String KEY = "0CoJUm6Qyw8W8jud";
    private static final String EXP = "010001";
    private static final String MOD = "00e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec"
            + "4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813"
            + "cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7";

    private static String aes(String text, String key) throws Exception {
        Cipher cipher = Cipher.getInstance("AES/CBC/PKCS5Padding");
        cipher.init(
                Cipher.ENCRYPT_MODE,
                new SecretKeySpec(key.getBytes(StandardCharsets.UTF_8), "AES"),
                new IvParameterSpec(IV.getBytes(StandardCharsets.UTF_8)));
        return Base64.getEncoder().encodeToString(cipher.doFinal(text.getBytes(StandardCharsets.UTF_8)));
    }

    public static void main(String[] args) throws Exception {
        String secret = "0123456789abcdef";
        String json = "{\"limit\":50,\"offset\":0,\"total\":true}";
        String params = aes(aes(json, KEY), secret);
        byte[] raw = secret.getBytes(StandardCharsets.UTF_8);
        StringBuilder hex = new StringBuilder();
        for (byte b : raw) {
            hex.append(String.format("%02x", b));
        }
        String enc = new BigInteger(hex.toString(), 16)
                .modPow(new BigInteger(EXP, 16), new BigInteger(MOD, 16))
                .toString(16);
        while (enc.length() < 256) {
            enc = "0" + enc;
        }
        System.out.println("params=" + params);
        System.out.println("encSecKey=" + enc);
    }
}
