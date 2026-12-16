package com.wordbubble.ch;

import android.app.Activity;
import android.content.SharedPreferences;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.util.Base64;

import com.gaa.sdk.auth.GaaSignInClient;
import com.gaa.sdk.auth.OnAuthListener;
import com.gaa.sdk.iap.AcknowledgeParams;
import com.gaa.sdk.iap.IapResult;
import com.gaa.sdk.iap.ProductDetail;
import com.gaa.sdk.iap.ProductDetailsParams;
import com.gaa.sdk.iap.PurchaseClient;
import com.gaa.sdk.iap.PurchaseClient.ResponseCode;
import com.gaa.sdk.iap.PurchaseClientStateListener;
import com.gaa.sdk.iap.PurchaseData;
import com.gaa.sdk.iap.PurchaseFlowParams;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.spec.X509EncodedKeySpec;
import java.util.Collections;
import java.util.List;
import java.util.Set;

/** ONE store V21 managed, non-consumable entitlement. Never log or export receipts. */
public final class WordBubbleStore extends GodotPlugin {
    private static final String PRODUCT = "wordbubble_ch_full";
    private static final String TYPE = PurchaseClient.ProductType.INAPP;
    private static final String PRICE_MICROS = Long.toString(1_900L * 1_000_000);
    private static final SignalInfo RESULT = new SignalInfo("store_result", String.class);

    private enum Action { CHECK, RESTORE, BUY }

    private final Handler main = new Handler(Looper.getMainLooper());
    private Request active;

    public WordBubbleStore(Godot godot) { super(godot); }

    @Override public String getPluginName() { return "WordBubbleStore"; }

    @Override public Set<SignalInfo> getPluginSignals() { return Collections.singleton(RESULT); }

    @UsedByGodot public void queryOwned() { begin(Action.CHECK); }

    @UsedByGodot public void restoreFull() { begin(Action.RESTORE); }

    @UsedByGodot public void buyFull() { begin(Action.BUY); }

    private static SharedPreferences cache(Activity activity) {
        return activity.getSharedPreferences("wordbubble_store", Activity.MODE_PRIVATE);
    }

    private static boolean verified(Activity activity, String key, String json, String signature) {
        if (key == null || TextUtils.isEmpty(json) || TextUtils.isEmpty(signature)) return false;
        try {
            return FullReceipt.verify(Base64.decode(key, Base64.DEFAULT), json,
                    Base64.decode(signature, Base64.DEFAULT), activity.getPackageName(), PRODUCT);
        } catch (IllegalArgumentException badEncoding) {
            return false;
        }
    }

    @UsedByGodot public boolean cachedFull() {
        Activity activity = getActivity();
        if (activity == null) return false;
        try {
            SharedPreferences saved = cache(activity);
            return verified(activity, licenseKey(activity),
                    saved.getString("receipt", null), saved.getString("signature", null));
        } catch (RuntimeException corruptCache) {
            return false;
        }
    }

    private void begin(Action action) {
        main.post(() -> {
            // Multiple taps share one in-flight result. Never queue another checkout.
            if (active != null) return;
            Activity activity = getActivity();
            if (activity == null || activity.isFinishing() || activity.isDestroyed()) {
                emitSignal(RESULT, "unavailable");
                return;
            }
            String key = licenseKey(activity);
            if (key == null) {
                emitSignal(RESULT, "unconfigured");
                return;
            }
            active = new Request(activity, action, key);
            active.dispatch(active::signIn);
        });
    }

    private static String licenseKey(Activity activity) {
        try {
            ApplicationInfo info = activity.getPackageManager().getApplicationInfo(
                    activity.getPackageName(), PackageManager.GET_META_DATA);
            String key = info.metaData == null ? null : info.metaData.getString("wordbubble.onestore.license");
            if (TextUtils.isEmpty(key)) return null;
            // Reject placeholders and malformed keys before any store UI can open.
            KeyFactory.getInstance("RSA").generatePublic(
                    new X509EncodedKeySpec(Base64.decode(key, Base64.DEFAULT)));
            return key;
        } catch (GeneralSecurityException | PackageManager.NameNotFoundException | RuntimeException e) {
            return null;
        }
    }

    @Override public void onMainDestroy() {
        if (active != null) active.close();
        main.removeCallbacksAndMessages(null);
        super.onMainDestroy();
    }

    private final class Request implements PurchaseClientStateListener {
        final Activity activity;
        final Action action;
        final String key;
        PurchaseClient client;
        boolean awaitingCheckout;
        boolean verifyingPurchase;
        final Runnable timeout = () -> finish(verifyingPurchase ? "pending" : "unavailable");

        Request(Activity activity, Action action, String key) {
            this.activity = activity;
            this.action = action;
            this.key = key;
        }

        // Serialize callbacks and discard late responses from an older connection.
        void dispatch(Runnable run) {
            main.post(() -> {
                if (active != this) return;
                try {
                    run.run();
                } catch (RuntimeException e) {
                    finish("error");
                }
            });
        }

        void signIn() {
            main.postDelayed(timeout, action == Action.CHECK ? 30_000 : action == Action.BUY ? 300_000 : 120_000);
            GaaSignInClient auth = GaaSignInClient.getClient(activity);
            OnAuthListener listener = result -> dispatch(() -> {
                if (!result.isSuccessful()) {
                    int code = result.getCode();
                    finish(code == GaaSignInClient.ResponseCode.SIGN_IN_CANCELED
                            || code == GaaSignInClient.ResponseCode.RESULT_USER_CANCELED
                            ? "cancelled" : "unavailable");
                    return;
                }
                client = PurchaseClient.newBuilder(activity)
                        .setBase64PublicKey(key)
                        .setListener((update, purchases) -> dispatch(() -> checkoutResult(update)))
                        .build();
                client.startConnection(this);
            });
            if (action == Action.CHECK) auth.silentSignIn(listener);
            else auth.launchSignInFlow(activity, listener);
        }

        @Override public void onSetupFinished(IapResult result) {
            dispatch(() -> {
                if (result.isSuccess()) query();
                else fail(result);
            });
        }

        @Override public void onServiceDisconnected() {
            dispatch(() -> finish(verifyingPurchase ? "pending" : "unavailable"));
        }

        void query() {
            client.queryPurchasesAsync(TYPE, (result, purchases) -> dispatch(() -> {
                if (!result.isSuccess()) {
                    fail(result);
                    return;
                }
                if (purchases == null) {
                    finish("error");
                    return;
                }
                checkInventory(purchases);
            }));
        }

        void checkInventory(List<PurchaseData> purchases) {
            for (PurchaseData purchase : purchases) {
                if (!PRODUCT.equals(purchase.getProductId())) continue;
                if (purchase.getPurchaseState() == PurchaseData.PurchaseState.CANCEL
                        || purchase.getPurchaseState() == PurchaseData.PurchaseState.REFUND) continue;
                if (purchase.getPurchaseState() != PurchaseData.PurchaseState.PURCHASED) {
                    finish("pending");
                    return;
                }
                // The SDK verifies signed data via setBase64PublicKey. A purchase
                // update alone never grants access; only current inventory does.
                if (!verified(activity, key, purchase.getOriginalJson(), purchase.getSignature())) {
                    finish("error");
                    return;
                }
                if (purchase.isAcknowledged()) {
                    grant(purchase);
                    return;
                }
                verifyingPurchase = true;
                AcknowledgeParams params = AcknowledgeParams.newBuilder().setPurchaseData(purchase).build();
                client.acknowledgeAsync(params, (result, original) -> dispatch(() -> {
                    // The callback contains the original pre-ack receipt.
                    if (result.isSuccess()) grant(purchase);
                    else if (result.getResponseCode() == ResponseCode.RESULT_ITEM_NOT_OWNED) finish("empty");
                    else finish("pending");
                }));
                return;
            }
            if (verifyingPurchase) finish("pending");
            else if (action == Action.BUY) fetchPrice();
            else finish("empty");
        }

        void grant(PurchaseData purchase) {
            cache(activity).edit().putString("receipt", purchase.getOriginalJson())
                    .putString("signature", purchase.getSignature()).apply();
            finish("owned");
        }

        void fetchPrice() {
            ProductDetailsParams params = ProductDetailsParams.newBuilder()
                    .setProductIdList(Collections.singletonList(PRODUCT)).setProductType(TYPE).build();
            client.queryProductDetailsAsync(params, (result, products) -> dispatch(() -> {
                if (!result.isSuccess()) {
                    fail(result);
                    return;
                }
                if (products == null || products.size() != 1) {
                    finish("unavailable");
                    return;
                }
                ProductDetail item = products.get(0);
                if (!PRODUCT.equals(item.getProductId()) || !TYPE.equals(item.getType())
                        || !"KRW".equals(item.getPriceCurrencyCode())
                        || !PRICE_MICROS.equals(item.getPriceAmountMicros())) {
                    finish("price_mismatch");
                    return;
                }
                if (activity.isFinishing() || activity.isDestroyed()) {
                    finish("unavailable");
                    return;
                }
                PurchaseFlowParams flow = PurchaseFlowParams.newBuilder()
                        .setProductId(PRODUCT).setProductType(TYPE).setQuantity(1).build();
                awaitingCheckout = true;
                verifyingPurchase = true;
                IapResult launch = client.launchPurchaseFlow(activity, flow);
                if (!launch.isSuccess()) checkoutResult(launch);
            }));
        }

        void checkoutResult(IapResult result) {
            if (!awaitingCheckout) return;
            awaitingCheckout = false;
            if (result.isSuccess() || result.getResponseCode() == ResponseCode.RESULT_ITEM_ALREADY_OWNED) {
                query();
            } else {
                fail(result);
            }
        }

        void fail(IapResult result) {
            switch (result.getResponseCode()) {
                case ResponseCode.RESULT_USER_CANCELED:
                    finish("cancelled");
                    break;
                case ResponseCode.RESULT_NEED_LOGIN:
                case ResponseCode.RESULT_NEED_UPDATE:
                case ResponseCode.RESULT_SERVICE_UNAVAILABLE:
                case ResponseCode.RESULT_BILLING_UNAVAILABLE:
                case ResponseCode.RESULT_ITEM_UNAVAILABLE:
                case ResponseCode.ERROR_SERVICE_DISCONNECTED:
                case ResponseCode.ERROR_SERVICE_TIMEOUT:
                    finish("unavailable");
                    break;
                default:
                    finish("error");
            }
        }

        void finish(String status) {
            if (active != this) return;
            // Preserve offline access on service errors, cancellation and pending checks.
            if ("empty".equals(status)) cache(activity).edit().clear().apply();
            close();
            emitSignal(RESULT, status);
        }

        void close() {
            active = null;
            main.removeCallbacks(timeout);
            if (client != null) {
                try {
                    client.endConnection();
                } catch (RuntimeException ignored) {
                    // Disconnect can race with removal of the store service.
                }
            }
        }
    }
}
