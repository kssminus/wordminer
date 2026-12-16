package com.wordbubble.ch;

import org.json.JSONException;
import org.json.JSONObject;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.Signature;
import java.security.spec.X509EncodedKeySpec;

/** Recheck the original signed V21 data, including when opening an offline game. */
final class FullReceipt {
    private FullReceipt() {}

    static boolean verify(byte[] publicKey, String original, byte[] signature, String packageName, String product) {
        try {
            Signature verifier = Signature.getInstance("SHA512withRSA");
            verifier.initVerify(KeyFactory.getInstance("RSA").generatePublic(new X509EncodedKeySpec(publicKey)));
            verifier.update(original.getBytes(StandardCharsets.UTF_8));
            if (!verifier.verify(signature)) return false;
            JSONObject receipt = new JSONObject(original);
            return packageName.equals(receipt.getString("packageName"))
                    && product.equals(receipt.getString("productId"))
                    && receipt.getInt("purchaseState") == 0
                    && !receipt.isNull("purchaseToken") && !receipt.getString("purchaseToken").isEmpty();
        } catch (GeneralSecurityException | JSONException e) {
            return false;
        }
    }
}
