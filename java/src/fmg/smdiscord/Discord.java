package fmg.smdiscord;

import java.io.ByteArrayOutputStream;
import java.net.URI;
import java.net.http.*;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.*;
import java.util.regex.*;

/**
 * Discord webhook calls: post (with a picture), edit (replace the picture), delete. One call at a time; waits when
 * Discord says the limit is used up (headers) or answers 429. Webhook URLs and tokens are never logged.
 */
final class Discord {
    static final Pattern WEBHOOK = Pattern.compile("^https://(?:ptb\\.|canary\\.)?discord(?:app)?\\.com/api/webhooks/(\\d+)/([\\w-]+)$");
    private static final String NO_PINGS = "{\"parse\":[]}";

    /** status -1 = no answer (network); id = message id of a post / edit */
    record Reply(int status, String body, String id, int code) {
        boolean ok() { return status >= 200 && status < 300; }
        /** Discord error code 10008 = the message is gone */
        boolean messageGone() { return status == 404 && code == 10008; }
        /** 10015 = webhook deleted, 401 = bad token */
        boolean webhookGone() { return (status == 404 && code == 10015) || status == 401; }
        String why() { return status < 0 ? body : "HTTP " + status + (body == null || body.isEmpty() ? "" : ": " + Discord.clean(body)); }
    }

    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(15)).build();
    private final String agent;

    Discord(String version) { this.agent = "DiscordBot (FMGServerManagementDiscord, " + version + ")"; }

    /** webhook id (the public number in the URL), or null when the URL isn't a Discord webhook */
    static String hookId(String url) {
        if (url == null) return null;
        Matcher m = WEBHOOK.matcher(url.trim());
        return m.matches() ? m.group(1) : null;
    }

    static String clean(String s) {
        s = s.replaceAll("https?://\\S+", "<url>");
        return s.length() > 300 ? s.substring(0, 300) : s;
    }

    static String payload(String content, String fileName) {
        Map<String, Object> p = new LinkedHashMap<>();
        p.put("content", content == null ? "" : content);
        p.put("allowed_mentions", Json.parse(NO_PINGS));
        if (fileName != null) {
            Map<String, Object> a = new LinkedHashMap<>();
            a.put("id", 0);
            a.put("filename", fileName);
            p.put("attachments", List.of(a));
        }
        return Json.write(p);
    }

    Reply post(String url, String content, byte[] png, String fileName) {
        return send(url.trim() + "?wait=true", "POST", payload(content, png == null ? null : fileName), png, fileName);
    }

    /** replaces the message's text and picture (attachments not listed in the payload are removed) */
    Reply edit(String url, String messageId, String content, byte[] png, String fileName) {
        return send(url.trim() + "/messages/" + messageId, "PATCH", payload(content, png == null ? null : fileName), png, fileName);
    }

    /** reads one of the webhook's own messages: used to notice a post deleted by hand (404, code 10008) */
    Reply get(String url, String messageId) {
        return send(url.trim() + "/messages/" + messageId, "GET", null, null, null);
    }

    Reply delete(String url, String messageId) {
        return send(url.trim() + "/messages/" + messageId, "DELETE", null, null, null);
    }

    private Reply send(String url, String method, String json, byte[] png, String fileName) {
        for (int attempt = 1; ; attempt++) {
            HttpResponse<String> r;
            try {
                r = http.send(build(url, method, json, png, fileName), HttpResponse.BodyHandlers.ofString());
            } catch (Exception e) {
                return new Reply(-1, "no answer from Discord (" + e.getClass().getSimpleName() + ")", null, 0);
            }
            int st = r.statusCode();
            String body = r.body() == null ? "" : r.body();
            if (st == 429 && attempt <= 5) {
                double wait = 2;
                try { wait = Json.num(Json.map(Json.parse(body)), "retry_after", 2); } catch (Exception ignored) {}
                Main.log("Discord asked to wait " + Math.round(wait * 10) / 10.0 + " s (rate limit)");
                pause(wait);
                continue;
            }
            // the limit for this webhook is used up: wait before the next call
            if ("0".equals(r.headers().firstValue("x-ratelimit-remaining").orElse(""))) {
                try { pause(Double.parseDouble(r.headers().firstValue("x-ratelimit-reset-after").orElse("1"))); }
                catch (NumberFormatException ignored) { pause(1); }
            }
            String id = null;
            int code = 0;
            if (!body.isEmpty() && body.startsWith("{")) {
                try {
                    Map<String, Object> m = Json.map(Json.parse(body));
                    if (st < 300) id = Json.str(m, "id"); else code = (int) Json.num(m, "code", 0);
                } catch (Exception ignored) {}
            }
            return new Reply(st, st < 300 ? "" : body, id, code);
        }
    }

    private static void pause(double seconds) {
        try { Thread.sleep((long) (Math.min(Math.max(seconds, 0.2), 120) * 1000)); } catch (InterruptedException e) { Thread.currentThread().interrupt(); }
    }

    private HttpRequest build(String url, String method, String json, byte[] png, String fileName) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofSeconds(60)).header("User-Agent", agent);
        if (json == null) return b.method(method, HttpRequest.BodyPublishers.noBody()).build();
        if (png == null) return b.header("Content-Type", "application/json").method(method, HttpRequest.BodyPublishers.ofString(json)).build();
        String bnd = "----fmg" + UUID.randomUUID().toString().replace("-", "");
        ByteArrayOutputStream body = new ByteArrayOutputStream();
        body.write(("--" + bnd + "\r\nContent-Disposition: form-data; name=\"payload_json\"\r\nContent-Type: application/json\r\n\r\n"
            + json + "\r\n--" + bnd + "\r\nContent-Disposition: form-data; name=\"files[0]\"; filename=\"" + fileName + "\"\r\n"
            + "Content-Type: image/png\r\n\r\n").getBytes(StandardCharsets.UTF_8));
        body.write(png);
        body.write(("\r\n--" + bnd + "--\r\n").getBytes(StandardCharsets.UTF_8));
        return b.header("Content-Type", "multipart/form-data; boundary=" + bnd)
            .method(method, HttpRequest.BodyPublishers.ofByteArray(body.toByteArray())).build();
    }
}
