import { appCheckVerifier } from "./app-check.mjs";
import { createHandler, rpcClient } from "./handler.mjs";

Deno.serve(createHandler({
  verifyAppCheck: appCheckVerifier({
    projectNumber: Deno.env.get("WORDMINER_FIREBASE_PROJECT_NUMBER"),
    appId: Deno.env.get("WORDMINER_FIREBASE_ANDROID_APP_ID"),
  }),
  passwordKey: Deno.env.get("WORDMINER_PASSWORD_KEY"),
  rpc: rpcClient({
    url: Deno.env.get("SUPABASE_URL"),
    serviceKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
  }),
}));
