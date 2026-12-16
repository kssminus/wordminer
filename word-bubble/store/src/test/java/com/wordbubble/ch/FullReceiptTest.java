package com.wordbubble.ch;

import java.nio.charset.StandardCharsets;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.Signature;

/** Local JVM test. Uses synthetic, ephemeral keys and receipts only. */
public final class FullReceiptTest {
    private static final String PACKAGE = "com.wordbubble.ch";
    private static final String PRODUCT = "wordbubble_ch_full";
    private static final String RECEIPT = "{\"packageName\":\"" + PACKAGE + "\",\"productId\":\""
            + PRODUCT + "\",\"purchaseState\":0,\"purchaseToken\":\"test\"}";

    private static byte[] sign(KeyPair key, String json) throws Exception {
        Signature signer = Signature.getInstance("SHA512withRSA");
        signer.initSign(key.getPrivate());
        signer.update(json.getBytes(StandardCharsets.UTF_8));
        return signer.sign();
    }

    private static void check(boolean ok, String reason) {
        if (!ok) throw new AssertionError(reason);
    }

    public static void main(String[] args) throws Exception {
        KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
        generator.initialize(2048);
        KeyPair key = generator.generateKeyPair();
        byte[] pub = key.getPublic().getEncoded();
        byte[] sig = sign(key, RECEIPT);
        check(FullReceipt.verify(pub, RECEIPT, sig, PACKAGE, PRODUCT), "valid receipt");
        check(!FullReceipt.verify(pub, RECEIPT + " ", sig, PACKAGE, PRODUCT), "modified data");
        check(!FullReceipt.verify(pub, RECEIPT, new byte[0], PACKAGE, PRODUCT), "empty signature");
        check(!FullReceipt.verify(generator.generateKeyPair().getPublic().getEncoded(), RECEIPT,
                sig, PACKAGE, PRODUCT), "wrong license");
        for (String invalid : new String[] {
                RECEIPT.replace(PACKAGE, "other.app"),
                RECEIPT.replace(PRODUCT, "other_product"),
                RECEIPT.replace(":0", ":1"),
                RECEIPT.replace(":0", ":2"),
                RECEIPT.replace(":0", ":3"),
                RECEIPT.replace("test", ""),
                RECEIPT.replace("\"test\"", "null"),
                RECEIPT.replace("purchaseState", "missing"),
                "{"
        }) {
            check(!FullReceipt.verify(pub, invalid, sign(key, invalid), PACKAGE, PRODUCT), invalid);
        }
        System.out.println("FullReceipt: 13 checks passed");
    }
}
