package fmg.smdiscord;

import java.awt.*;
import java.awt.font.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.List;
import javax.imageio.ImageIO;

/**
 * Draws the posters approved in the Workbench (tools/workbench/mockups.html, 2026-12-12), both themes:
 * The Pantheon (leaderboard) and Hall of Legends 1080x1560, feed and handoff cards 1200x630.
 * Sizes and colours follow the mockup's CSS; fonts and gem pictures are bundled in the JAR (the server has 8 fonts).
 */
final class Poster {
    // ---- colours -----------------------------------------------------------------------------------------------------
    static Color hex(String h) { return new Color(Integer.parseInt(h.substring(1), 16)); }
    static Color rgba(int r, int g, int b, double a) { return new Color(r, g, b, (int) Math.round(a * 255)); }
    static Color alpha(Color c, double a) { return new Color(c.getRed(), c.getGreen(), c.getBlue(), (int) Math.round(a * 255)); }

    static final Map<String, Color> TIER = Map.of("N", hex("#c9c4b8"), "R", hex("#5ea8ff"), "L", hex("#ffbf47"), "M", hex("#b87aff"));
    static final Map<String, String> LETTER = Map.of("Normal", "N", "Rare", "R", "Legendary", "L", "Mythic", "M");
    static final Map<String, String> SHAPE = Map.of("N", "normal", "R", "rare", "L", "legendary", "M", "mythic");
    static final Map<String, String> TIER_NAME = Map.of("N", "Normal", "R", "Rare", "L", "Legendary", "M", "Mythic");

    static String letter(String tier) { return LETTER.getOrDefault(tier, "N"); }

    // short texts from the approved designs (the RNGesus requirement texts are longer)
    static final Map<String, String> TITLE_DESC = Map.of("kills", "Most zombie kills · this life", "skills", "Highest total skill levels",
        "alive", "Longest alive", "pvp", "Most player kills · this life");
    static final Map<String, String> FIRST_DESC = Map.of("firstNpc", "First to kill an NPC", "firstPvp", "First to kill another player",
        "tenPvp", "First to kill 10 players");

    // ---- fonts -------------------------------------------------------------------------------------------------------
    private static Font ANTON, OSW_M, OSW_SB, OSW_B, CIN_B, CIN_BL, INT_M, INT_SB, INT_B, INT_XB, INT_MI;
    private static final FontRenderContext FRC = new FontRenderContext(null, true, true);

    static synchronized void init() throws Exception {
        if (ANTON != null) return;
        ANTON = res("Anton-Regular"); OSW_M = res("Oswald-Medium"); OSW_SB = res("Oswald-SemiBold"); OSW_B = res("Oswald-Bold");
        CIN_B = res("Cinzel-Bold"); CIN_BL = res("Cinzel-Black");
        INT_M = res("Inter-Medium"); INT_SB = res("Inter-SemiBold"); INT_B = res("Inter-Bold"); INT_XB = res("Inter-ExtraBold");
        INT_MI = res("Inter-MediumItalic");
        FATES = pic("/art/fates.jpg");
        LOGO = pic("/art/fmg-logo.png");
    }

    // FMG brand art for the Default theme (owner, 2026-12-12: fine for the public repo and mod): the FMG badge from the
    // mod thumbnails, and the three Fates joined by their thread (Atropos | Lachesis | Clotho, 3 square panels)
    private static BufferedImage FATES, LOGO;

    private static BufferedImage pic(String path) {
        try (InputStream in = Poster.class.getResourceAsStream(path)) {
            if (in != null) return ImageIO.read(in);
        } catch (Exception e) { Main.log("picture " + path + " unreadable: " + e); }
        Main.log("picture missing from the JAR: " + path);
        return null;
    }

    static final int ATROPOS = 0, LACHESIS = 1, CLOTHO = 2;
    private static final BufferedImage[] FATE_PANELS = new BufferedImage[3];

    static synchronized BufferedImage fate(int i) {
        if (FATES == null) return null;
        if (FATE_PANELS[i] == null) {
            int w = FATES.getWidth() / 3;
            FATE_PANELS[i] = FATES.getSubimage(i * w, 0, w, FATES.getHeight());
        }
        return FATE_PANELS[i];
    }

    private static Font res(String name) throws Exception {
        try (InputStream in = Poster.class.getResourceAsStream("/fonts/" + name + ".ttf")) {
            if (in == null) throw new IllegalStateException("font missing from the JAR: " + name);
            return Font.createFont(Font.TRUETYPE_FONT, in);
        }
    }

    static Font size(Font f, double size, double trackingPx) {
        Font out = f.deriveFont((float) size);
        if (trackingPx != 0) out = out.deriveFont(Map.of(TextAttribute.TRACKING, (float) (trackingPx / size)));
        return out;
    }

    // ---- theme -------------------------------------------------------------------------------------------------------
    static final class Theme {
        boolean thunder;
        Color text, muted, accent, accent2, edge, panelTop, panelBot, footChicken;
        float edgew, rad, hdls;
        BufferedImage art, logo;   // art: Thunderdome the server's art, Default the Fates strip; logo: the FMG badge (both)

        Font head(double s) { return size(thunder ? ANTON : CIN_B, s, hdls); }
        Font head(double s, double ls) { return size(thunder ? ANTON : CIN_B, s, ls); }
        Font headBlack(double s) { return size(thunder ? ANTON : CIN_BL, s, 0); }
        Font body(int weight, double s, double ls) {
            Font f = thunder ? (weight <= 500 ? OSW_M : weight == 600 ? OSW_SB : OSW_B)
                             : (weight <= 500 ? INT_M : weight == 600 ? INT_SB : weight == 700 ? INT_B : INT_XB);
            return size(f, s, ls);
        }
        Font italic(double s) {
            if (!thunder) return size(INT_MI, s, 0);
            return size(OSW_M, s, 0).deriveFont(AffineTransform.getShearInstance(-0.2, 0));   // Oswald has no italic
        }
    }

    static Theme theme(String name, BufferedImage art) {
        Theme t = new Theme();
        t.thunder = "Thunderdome".equalsIgnoreCase(name);
        if (t.thunder) {
            t.text = hex("#f6e9d2"); t.muted = hex("#c2ab8b"); t.accent = hex("#f5b53a"); t.accent2 = hex("#e0742b");
            t.edge = hex("#7a4a22"); t.edgew = 3; t.rad = 6; t.hdls = 2;
            t.panelTop = rgba(38, 24, 14, .88); t.panelBot = rgba(22, 14, 9, .92); t.footChicken = hex("#c98a45");
            t.art = art;
            t.logo = LOGO;   // the FMG badge in the footers of both themes (owner, 2026-12-12)
        } else {
            t.text = hex("#eef1f6"); t.muted = hex("#9aa3b2"); t.accent = hex("#ffd14d"); t.accent2 = hex("#c9a64a");
            t.edge = hex("#2d3646"); t.edgew = 2; t.rad = 12; t.hdls = 1;
            t.panelTop = rgba(29, 35, 47, .92); t.panelBot = rgba(18, 22, 30, .94); t.footChicken = hex("#ffd14d");
            t.art = FATES;
            t.logo = LOGO;
        }
        return t;
    }

    // ---- names (English names come from players' games through the outbox; a dedicated server has none) --------------
    static final class Names {
        final Map<String, Object> ach, items;

        Names(Map<String, Object> names) { ach = Json.map(names, "ach"); items = Json.map(names, "items"); }

        boolean hasAch(String id) { return id == null || ach.get(id) instanceof Map; }
        boolean hasItem(String type) { return type == null || items.get(type) != null; }
        String title(String id) { String t = Json.str(Json.map(ach.get(id)), "t"); return t != null ? t : pretty(id); }
        String deed(String id) { String d = Json.str(Json.map(ach.get(id)), "d"); return d != null ? d : ""; }
        String item(String type) {
            if (type == null) return null;
            String n = Json.str(items, type);
            return n != null ? n : pretty(type.substring(type.indexOf('.') + 1));
        }

        /** skillFitness10 -> Skill Fitness 10, BaseballBat_Nails -> Baseball Bat Nails */
        static String pretty(String id) {
            if (id == null) return "?";
            String s = id.replace('_', ' ').replaceAll("([a-z])([A-Z0-9])", "$1 $2").replaceAll("([0-9])([A-Za-z])", "$1 $2");
            return s.isEmpty() ? id : Character.toUpperCase(s.charAt(0)) + s.substring(1);
        }
    }

    // ---- small formatters --------------------------------------------------------------------------------------------
    static String num(double v) { return String.format(Locale.ENGLISH, "%,d", Math.round(v)); }

    static String statValue(String stat, double v) {
        if ("alive".equals(stat)) {                       // RNGesus counts hours survived
            if (v < 24) return Math.round(v) + " h";
            long d = (long) Math.floor(v / 24);
            return d + (d == 1 ? " day" : " days");
        }
        if ("skills".equals(stat)) return num(v) + (Math.round(v) == 1 ? " level" : " levels");
        return num(v) + (Math.round(v) == 1 ? " kill" : " kills");
    }

    static final DateTimeFormatter DATE = DateTimeFormatter.ofPattern("d MMM yyyy", Locale.ENGLISH);

    static ZoneOffset zone(Map<String, Object> m) {
        double h = Json.num(m, "tz", 0);
        if (h != h || h < -12 || h > 14) h = 0;
        return ZoneOffset.ofTotalSeconds((int) Math.round(h * 3600));
    }

    static String date(double ms, ZoneOffset z) { return Instant.ofEpochMilli((long) ms).atOffset(z).toLocalDate().format(DATE); }

    static String date(String ymd) {
        try { return LocalDate.parse(ymd).format(DATE); } catch (Exception e) { return ymd; }
    }

    static String up(String s) { return s == null ? "" : s.toUpperCase(Locale.ROOT); }

    // ---- text ----------------------------------------------------------------------------------------------------------
    static Font shown(Font f, String s) {
        if (f.canDisplayUpTo(s) == -1) return f;   // a name with characters the font lacks: the system sans font
        return new Font(Font.SANS_SERIF, Font.BOLD, 1).deriveFont(f.getSize2D());
    }

    static TextLayout lay(String s, Font f) {
        if (s == null || s.isEmpty()) s = " ";
        return new TextLayout(s, shown(f, s), FRC);
    }

    static float adv(String s, Font f) { return lay(s, f).getAdvance(); }

    /** baseline that centres the text's ascent+descent in a line box (CSS line-height) */
    static float base(String s, Font f, double top, double lineH) {
        TextLayout l = lay(s, f);
        return (float) (top + (lineH - (l.getAscent() + l.getDescent())) / 2 + l.getAscent());
    }

    static Font fit(Font f, String s, double maxW, double minSize) {
        Font g = f;
        float sz = f.getSize2D();
        while (sz > minSize && adv(s, g) > maxW) { sz -= 1; g = f.deriveFont(sz); }
        return g;
    }

    static String cut(String s, Font f, double maxW) {
        if (adv(s, f) <= maxW) return s;
        while (s.length() > 1 && adv(s + "...", f) > maxW) s = s.substring(0, s.length() - 1);
        return s.trim() + "...";
    }

    static final int LEFT = 0, CENTER = 1, RIGHT = 2;

    static float text(Graphics2D g, String s, Font f, Paint p, double x, double base, int align) {
        if (s == null || s.isEmpty()) return 0;
        TextLayout l = lay(s, f);
        float w = l.getAdvance();
        double x0 = align == CENTER ? x - w / 2 : align == RIGHT ? x - w : x;
        g.setPaint(p);
        l.draw(g, (float) x0, (float) base);
        return w;
    }

    /** gold title text: Thunderdome gradient with a dark drop shadow, Default yellow with a soft glow */
    static void gold(Graphics2D g, Theme t, String s, Font f, double x, double base, int align, double boxTop, double boxBot) {
        TextLayout l = lay(s, f);
        float w = l.getAdvance();
        double x0 = align == CENTER ? x - w / 2 : align == RIGHT ? x - w : x;
        Shape sh = l.getOutline(AffineTransform.getTranslateInstance(x0, base));
        if (t.thunder) {
            Shape down = AffineTransform.getTranslateInstance(0, 4).createTransformedShape(sh);
            blur(g, Color.BLACK, 18, .8, false, 0, sh, down);
            g.setColor(hex("#3a1d08"));
            g.fill(down);
            g.setPaint(new LinearGradientPaint(0, (float) boxTop, 0, (float) Math.max(boxBot, boxTop + 1), new float[]{0, .45f, .75f, 1},
                new Color[]{hex("#fff1b0"), hex("#f7c24a"), hex("#d07a17"), hex("#8f4a0c")}));
            g.fill(sh);
        } else {
            blur(g, t.accent, 30, .35, false, 0, sh);
            g.setColor(t.accent);
            g.fill(sh);
        }
    }

    // ---- blur (CSS box-shadow / drop-shadow: 3 box passes ~ a gaussian with sigma = blur / 2) ------------------------
    static void blur(Graphics2D g, Color c, double blur, double opacity, boolean stroke, double strokeW, Shape... shapes) {
        Rectangle2D bb = null;
        for (Shape s : shapes) bb = bb == null ? s.getBounds2D() : bb.createUnion(s.getBounds2D());
        if (bb == null) return;
        int pad = (int) Math.ceil(blur * 1.6 + strokeW + 2);
        int bx = (int) Math.floor(bb.getX()) - pad, by = (int) Math.floor(bb.getY()) - pad;
        int w = (int) Math.ceil(bb.getWidth()) + pad * 2, h = (int) Math.ceil(bb.getHeight()) + pad * 2;
        BufferedImage m = new BufferedImage(w, h, BufferedImage.TYPE_INT_ARGB);
        Graphics2D mg = m.createGraphics();
        mg.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        mg.translate(-bx, -by);
        mg.setColor(Color.WHITE);
        for (Shape s : shapes) {
            if (stroke) { mg.setStroke(new BasicStroke((float) strokeW)); mg.draw(s); } else mg.fill(s);
        }
        mg.dispose();
        int[] px = m.getRGB(0, 0, w, h, null, 0, w);
        int[] a = new int[px.length], tmp = new int[px.length];
        for (int i = 0; i < px.length; i++) a[i] = px[i] >>> 24;
        int r = (int) Math.max(1, Math.round(blur / 2));
        for (int pass = 0; pass < 3; pass++) { boxH(a, tmp, w, h, r); boxV(tmp, a, w, h, r); }
        int rgb = c.getRGB() & 0xFFFFFF;
        double k = c.getAlpha() / 255.0 * opacity;
        for (int i = 0; i < px.length; i++) px[i] = ((int) Math.min(255, Math.round(a[i] * k)) << 24) | rgb;
        m.setRGB(0, 0, w, h, px, 0, w);
        g.drawImage(m, bx, by, null);
    }

    private static void boxH(int[] src, int[] dst, int w, int h, int r) {
        int div = 2 * r + 1;
        for (int y = 0; y < h; y++) {
            int row = y * w, sum = 0;
            for (int x = 0; x <= r && x < w; x++) sum += src[row + x];
            for (int x = 0; x < w; x++) {
                dst[row + x] = sum / div;
                int out = x - r, in = x + r + 1;
                if (out >= 0) sum -= src[row + out];
                if (in < w) sum += src[row + in];
            }
        }
    }

    private static void boxV(int[] src, int[] dst, int w, int h, int r) {
        int div = 2 * r + 1;
        for (int x = 0; x < w; x++) {
            int sum = 0;
            for (int y = 0; y <= r && y < h; y++) sum += src[y * w + x];
            for (int y = 0; y < h; y++) {
                dst[y * w + x] = sum / div;
                int out = y - r, in = y + r + 1;
                if (out >= 0) sum -= src[out * w + x];
                if (in < h) sum += src[in * w + x];
            }
        }
    }

    // ---- shapes: FMG chicken (mockup stand-in silhouette), crown, laurel ---------------------------------------------
    private static Shape chickenShape;

    static synchronized Shape chicken() {
        if (chickenShape != null) return chickenShape;
        Area a = new Area();
        a.add(new Area(new Ellipse2D.Double(61 - 4.5, 17 - 4.5, 9, 9)));
        a.add(new Area(new Ellipse2D.Double(67 - 5, 13.5 - 5, 10, 10)));
        a.add(new Area(new Ellipse2D.Double(73.5 - 4.5, 16 - 4.5, 9, 9)));
        a.add(new Area(new Ellipse2D.Double(67 - 12.5, 30 - 12.5, 25, 25)));
        a.add(new Area(new Polygon(new int[]{78, 90, 78}, new int[]{26, 31, 35}, 3)));
        a.add(new Area(new Ellipse2D.Double(77 - 3.4, 41 - 5.5, 6.8, 11)));
        Path2D b = new Path2D.Double();
        b.moveTo(56, 34); b.quadTo(50, 48, 30, 50); b.quadTo(14, 44, 8, 30); b.quadTo(12, 46, 10, 52); b.quadTo(4, 50, 2, 44);
        b.quadTo(4, 60, 18, 70); b.quadTo(30, 82, 52, 80); b.quadTo(72, 78, 76, 58); b.quadTo(78, 44, 70, 40); b.closePath();
        a.add(new Area(b));
        a.add(new Area(new Rectangle2D.Double(40, 78, 4, 14)));
        a.add(new Area(new Rectangle2D.Double(54, 78, 4, 14)));
        Path2D f = new Path2D.Double();
        f.moveTo(34, 94); f.lineTo(44, 90); f.lineTo(46, 94); f.closePath();
        f.moveTo(48, 94); f.lineTo(58, 90); f.lineTo(62, 94); f.closePath();
        a.add(new Area(f));
        a.subtract(new Area(new Ellipse2D.Double(70 - 2.6, 28 - 2.6, 5.2, 5.2)));   // the eye
        chickenShape = a;
        return a;
    }

    static void chicken(Graphics2D g, double x, double y, double size, Color c) {
        AffineTransform at = new AffineTransform();
        at.translate(x, y);
        at.scale(size / 100, size / 100);
        g.setColor(c);
        g.fill(at.createTransformedShape(chicken()));
    }

    static double mark(Graphics2D g, Theme t, double x, double midY, double size) {
        if (t.logo == null) { chicken(g, x, midY - size / 2, size, t.footChicken); return size; }
        double w = size * t.logo.getWidth() / t.logo.getHeight();
        g.drawImage(t.logo, (int) Math.round(x), (int) Math.round(midY - size / 2), (int) Math.round(w), (int) Math.round(size), null);
        return w;
    }

    static void crown(Graphics2D g, double x, double y, double w, Color c) {
        Path2D p = new Path2D.Double();
        p.moveTo(3, 30); p.lineTo(0, 6); p.lineTo(14, 16); p.lineTo(25, 0); p.lineTo(36, 16); p.lineTo(50, 6); p.lineTo(47, 30); p.closePath();
        p.append(new Rectangle2D.Double(3, 31, 44, 4), false);
        AffineTransform at = new AffineTransform();
        at.translate(x, y);
        at.scale(w / 50, w / 50);
        g.setColor(c);
        g.fill(at.createTransformedShape(p));
    }

    static void laurel(Graphics2D g, double x, double y, Color c) {
        g.setColor(c);
        g.setStroke(new BasicStroke(3));
        for (int side = 0; side < 2; side++) {
            for (int i = 0; i < 7; i++) {
                double deg = side == 0 ? 100 + i * 24 : 80 - i * 24;
                double a = Math.toRadians(deg), cx = x + 60 + 50 * Math.cos(a), cy = y + 60 + 50 * Math.sin(a);
                Shape e = new Ellipse2D.Double(cx - 11, cy - 5, 22, 10);
                g.draw(AffineTransform.getRotateInstance(Math.toRadians(deg + 90), cx, cy).createTransformedShape(e));
            }
        }
    }

    // ---- RNGesus gem in its tier socket (layers as RNGesus UI_AuraTab T.drawGem; pictures bundled from media/ui) -----
    private static final Map<String, BufferedImage> PICS = new HashMap<>();

    static synchronized BufferedImage pic(String layer, String shape, Color tint) {
        String key = layer + "_" + shape + (tint == null ? "" : "#" + Integer.toHexString(tint.getRGB()));
        if (PICS.containsKey(key)) return PICS.get(key);
        BufferedImage out = null;
        try (InputStream in = Poster.class.getResourceAsStream("/gems/aura_" + layer + "_" + shape + ".png")) {
            if (in != null) {
                BufferedImage src = ImageIO.read(in);
                out = new BufferedImage(src.getWidth(), src.getHeight(), BufferedImage.TYPE_INT_ARGB);
                for (int y = 0; y < src.getHeight(); y++) for (int x = 0; x < src.getWidth(); x++) {
                    int p = src.getRGB(x, y);
                    out.setRGB(x, y, tint == null ? p : (p & 0xFF000000) | (tint.getRGB() & 0xFFFFFF));
                }
            }
        } catch (Exception e) { Main.log("gem picture " + key + " unreadable: " + e); }
        PICS.put(key, out);
        return out;
    }

    static void layer(Graphics2D g, BufferedImage img, double x, double y, double size, double opacity) {
        if (img == null) return;
        Composite old = g.getComposite();
        g.setComposite(AlphaComposite.getInstance(AlphaComposite.SRC_OVER, (float) opacity));
        g.drawImage(img, (int) Math.round(x), (int) Math.round(y), (int) Math.round(size), (int) Math.round(size), null);
        g.setComposite(old);
    }

    static void gemSlot(Graphics2D g, String t, double x, double y, double size) {
        String s = SHAPE.get(t);
        Color c = TIER.get(t);
        boolean metal = t.equals("L") || t.equals("M");
        if (!t.equals("N")) layer(g, pic("glow", s, c), x, y, size, .75);
        layer(g, metal ? pic("sock", s, null) : pic("sock", s, hex("#b9b2a4")), x, y, size, 1);
        layer(g, pic("halo", s, c), x, y, size, .55);
        layer(g, pic("gem", s, c), x, y, size, 1);
        layer(g, pic("facets", s, null), x, y, size, 1);
        if (metal) layer(g, pic("shine", s, null), x, y, size, .7);
        if (!t.equals("N")) layer(g, pic("edge", s, c), x, y, size, .9);
    }

    // ---- backgrounds ---------------------------------------------------------------------------------------------------
    static Graphics2D gfx(BufferedImage img) {
        Graphics2D g = img.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_FRACTIONALMETRICS, RenderingHints.VALUE_FRACTIONALMETRICS_ON);
        g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL, RenderingHints.VALUE_STROKE_PURE);
        g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BICUBIC);
        g.setRenderingHint(RenderingHints.KEY_RENDERING, RenderingHints.VALUE_RENDER_QUALITY);
        return g;
    }

    /** CSS radial-gradient ellipse (farthest-corner): centre, radii, colour stops */
    static Paint ellipse(double cx, double cy, double rx, double ry, float[] stops, Color[] cols) {
        AffineTransform at = new AffineTransform();
        at.translate(cx, cy);
        at.scale(1, ry / rx);
        at.translate(-cx, -cy);
        return new RadialGradientPaint(new Point2D.Double(cx, cy), (float) rx, new Point2D.Double(cx, cy), stops, cols,
            MultipleGradientPaint.CycleMethod.NO_CYCLE, MultipleGradientPaint.ColorSpaceType.SRGB, at);
    }

    /** Thunderdome: iron grid lines every 90 px and a warm glow from below */
    static void thunderGrid(Graphics2D g, int w, int h) {
        Color c = rgba(224, 116, 43, .28);
        g.setPaint(ellipse(w / 2.0, h * 1.2, w / 2.0 * Math.sqrt(2), h * 1.2 * Math.sqrt(2), new float[]{0, .6f, 1},
            new Color[]{c, alpha(c, 0), alpha(c, 0)}));
        g.fillRect(0, 0, w, h);
        g.setColor(rgba(0, 0, 0, .18));
        for (int x = 0; x < w; x += 90) g.fillRect(x, 0, 3, h);
        for (int y = 0; y < h; y += 90) g.fillRect(0, y, w, 3);
    }

    static void defaultBg(Graphics2D g, int w, int h) {
        g.setPaint(ellipse(w / 2.0, 0, w / 2.0 * Math.sqrt(2), h * Math.sqrt(2), new float[]{0, .55f, 1},
            new Color[]{hex("#273146"), hex("#12161e"), hex("#0c0f14")}));
        g.fillRect(0, 0, w, h);
    }

    static void posterBackground(Graphics2D g, Theme t, int w, int h) {
        if (t.thunder) {
            g.setColor(hex("#160f0b"));
            g.fillRect(0, 0, w, h);
            thunderGrid(g, w, h);
            if (t.art != null) {   // the band: the server's art 1080 wide, background-position center 8%
                double ah = t.art.getHeight() * 1080.0 / t.art.getWidth();
                Shape old = g.getClip();
                g.clipRect(0, 0, 1080, 430);
                g.drawImage(t.art, 0, (int) Math.round((430 - ah) * .08), 1080, (int) Math.round(ah), null);
                g.setClip(old);
            }
            g.setPaint(new LinearGradientPaint(0, 0, 0, 430, new float[]{0, .35f, .7f, 1},
                new Color[]{rgba(22, 15, 11, 0), rgba(22, 15, 11, 0), rgba(22, 15, 11, .75), hex("#160f0b")}));
            g.fillRect(0, 0, 1080, 430);
        } else {
            defaultBg(g, w, h);
            if (t.art != null) g.drawImage(fadedBand(t.art), 0, 0, null);
            double r = Math.hypot(540, 258);
            Color c = rgba(255, 209, 77, .16);
            g.setPaint(new RadialGradientPaint(new Point2D.Double(540, 172), (float) r, new float[]{0, .55f, 1}, new Color[]{c, alpha(c, 0), alpha(c, 0)}));
            g.fillRect(0, 0, 1080, 430);
            if (t.art == null) chicken(g, 540 - 105, 40, 210, rgba(255, 209, 77, .09));   // watermark (.10 at opacity .9)
        }
    }

    private static BufferedImage bandCache, bandFrom;

    /** the Fates strip 1080 wide at the top, fully shown down to y 170, faded out by y 380 (the title sits at 282) */
    static synchronized BufferedImage fadedBand(BufferedImage art) {
        if (bandFrom == art && bandCache != null) return bandCache;
        int W = 1080, H = 430;
        BufferedImage out = new BufferedImage(W, H, BufferedImage.TYPE_INT_ARGB);
        Graphics2D g = gfx(out);
        int ah = (int) Math.round(art.getHeight() * (double) W / art.getWidth());
        g.drawImage(art, 0, (int) Math.round((H - ah) * .08), W, ah, null);
        g.dispose();
        for (int y = 0; y < H; y++) {
            double k = .92 * (y < 170 ? 1 : Math.max(0, 1 - (y - 170) / 210.0));
            for (int x = 0; x < W; x++) {
                int p = out.getRGB(x, y);
                out.setRGB(x, y, ((int) Math.round((p >>> 24) * k) << 24) | (p & 0xFFFFFF));
            }
        }
        bandFrom = art;
        bandCache = out;
        return out;
    }

    static void cardBackground(Graphics2D g, Theme t, int fate) {
        if (t.thunder) {
            double len = 1200 * Math.sin(Math.toRadians(120)) + 630 * Math.abs(Math.cos(Math.toRadians(120)));
            double dx = Math.sin(Math.toRadians(120)) * len / 2, dy = -Math.cos(Math.toRadians(120)) * len / 2;
            g.setPaint(new LinearGradientPaint((float) (600 - dx), (float) (315 - dy), (float) (600 + dx), (float) (315 + dy),
                new float[]{0, .6f, 1}, new Color[]{hex("#24170e"), hex("#120c08"), hex("#1d120a")}));
            g.fillRect(0, 0, 1200, 630);
            thunderGrid(g, 1200, 630);
            if (t.art != null) g.drawImage(cardArt(t.art, true, .18), 640, 0, null);
        } else {
            defaultBg(g, 1200, 630);
            BufferedImage f = t.art == null ? null : fate(fate);
            if (f != null) g.drawImage(cardArt(f, false, .24), 640, 0, null);
            else chicken(g, 1200 - 30 - 260, 630 - 20 - 260, 260, rgba(255, 209, 77, .06));
        }
    }

    private static final Map<BufferedImage, BufferedImage> CARD_ART = new IdentityHashMap<>();

    /** the art faded in the card's top-right corner: 560 wide, fading left and down; Thunderdome also grayscale(.4) sepia(.5) */
    static synchronized BufferedImage cardArt(BufferedImage art, boolean sepia, double opacity) {
        if (CARD_ART.containsKey(art)) return CARD_ART.get(art);
        int W = 560, H = 420;
        BufferedImage out = new BufferedImage(W, H, BufferedImage.TYPE_INT_ARGB);
        Graphics2D g = gfx(out);
        g.drawImage(art, 0, 0, W, (int) Math.round(art.getHeight() * (double) W / art.getWidth()), null);
        g.dispose();
        double a = sepia ? .6 : 1, s = sepia ? .5 : 1;   // 1 - amount (1 = no filter)
        double[][] gray = {{.2126 + .7874 * a, .7152 - .7152 * a, .0722 - .0722 * a}, {.2126 - .2126 * a, .7152 + .2848 * a, .0722 - .0722 * a},
            {.2126 - .2126 * a, .7152 - .7152 * a, .0722 + .9278 * a}};
        double[][] sep = {{.393 + .607 * s, .769 - .769 * s, .189 - .189 * s}, {.349 - .349 * s, .686 + .314 * s, .168 - .168 * s},
            {.272 - .272 * s, .534 - .534 * s, .131 + .869 * s}};
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
            int p = out.getRGB(x, y);
            double r = p >> 16 & 255, gg = p >> 8 & 255, b = p & 255;
            double r1 = gray[0][0] * r + gray[0][1] * gg + gray[0][2] * b, g1 = gray[1][0] * r + gray[1][1] * gg + gray[1][2] * b,
                b1 = gray[2][0] * r + gray[2][1] * gg + gray[2][2] * b;
            double r2 = sep[0][0] * r1 + sep[0][1] * g1 + sep[0][2] * b1, g2 = sep[1][0] * r1 + sep[1][1] * g1 + sep[1][2] * b1,
                b2 = sep[2][0] * r1 + sep[2][1] * g1 + sep[2][2] * b1;
            double mx = Math.min(1, x / (W * .55)), my = y < H * .6 ? 1 : Math.max(0, 1 - (y - H * .6) / (H * .4));
            int al = (int) Math.round((p >>> 24) * opacity * mx * my);
            out.setRGB(x, y, al << 24 | clamp(r2) << 16 | clamp(g2) << 8 | clamp(b2));
        }
        CARD_ART.put(art, out);
        return out;
    }

    private static int clamp(double v) { return (int) Math.max(0, Math.min(255, Math.round(v))); }

    // ---- panels --------------------------------------------------------------------------------------------------------
    static void panel(Graphics2D g, Theme t, double x, double y, double w, double h) {
        RoundRectangle2D box = new RoundRectangle2D.Double(x, y, w, h, t.rad * 2, t.rad * 2);
        blur(g, rgba(0, 0, 0, .45), 30, 1, false, 0, AffineTransform.getTranslateInstance(0, 10).createTransformedShape(box));
        g.setPaint(new GradientPaint(0, (float) y, t.panelTop, 0, (float) (y + h), t.panelBot));
        g.fill(box);
        double e = t.edgew;
        g.setColor(t.edge);
        g.setStroke(new BasicStroke((float) e));
        g.draw(new RoundRectangle2D.Double(x + e / 2, y + e / 2, w - e, h - e, t.rad * 2 - e, t.rad * 2 - e));
        g.setColor(rgba(255, 255, 255, .04));
        g.setStroke(new BasicStroke(1));
        g.draw(new RoundRectangle2D.Double(x + e + .5, y + e + .5, w - 2 * e - 1, h - 2 * e - 1, Math.max(0, t.rad * 2 - 2 * e), Math.max(0, t.rad * 2 - 2 * e)));
        if (t.thunder) {   // rivets
            for (double rx : new double[]{x + 7, x + w - 16}) {
                g.setPaint(new RadialGradientPaint(new Point2D.Double(rx + 3.15, y + 7 + 3.15), 6.4f, new float[]{0, 1},
                    new Color[]{hex("#d9a066"), hex("#5a3313")}));
                g.fill(new Ellipse2D.Double(rx, y + 7, 9, 9));
            }
        }
    }

    static void roundFill(Graphics2D g, Paint p, double x, double y, double w, double h, double rad) {
        g.setPaint(p);
        g.fill(new RoundRectangle2D.Double(x, y, w, h, rad * 2, rad * 2));
    }

    static void roundStroke(Graphics2D g, Color c, double x, double y, double w, double h, double rad, double sw) {
        g.setColor(c);
        g.setStroke(new BasicStroke((float) sw));
        g.draw(new RoundRectangle2D.Double(x + sw / 2, y + sw / 2, w - sw, h - sw, Math.max(0, rad * 2 - sw), Math.max(0, rad * 2 - sw)));
    }

    // ---- posters: The Pantheon and Hall of Legends -------------------------------------------------------------------
    static final int PW = 1080, PH = 1560;

    /** The Pantheon from FMGServerManagement_board.json */
    static BufferedImage pantheon(Map<String, Object> b, Names n, Theme t) {
        String season = Json.str(b, "season");
        String right = "Day " + Json.str(b, "seasonDay") + (b.get("ms") != null ? " · " + date(Json.num(b, "ms", 0), zone(b)) : "");
        return poster(b, n, t, false, season, right, null);
    }

    /** Hall of Legends from a seasonEnd event's final standings */
    static BufferedImage legends(Map<String, Object> fin, Names n, Theme t) {
        ZoneOffset z = zone(fin);
        String start = Json.str(fin, "startDate") != null ? date(Json.str(fin, "startDate")) : date(Json.num(fin, "startMs", 0), z);
        String end = Json.str(fin, "endDate") != null ? date(Json.str(fin, "endDate")) : date(Json.num(fin, "endMs", 0), z);
        long days = Math.max(1, Math.round(Json.num(fin, "days", Json.num(fin, "seasonDay", 1))));
        return poster(fin, n, t, true, Json.str(fin, "season"), "Season ended · " + end,
            start + " – " + end + " · " + days + (days == 1 ? " day" : " days"));
    }

    private static BufferedImage poster(Map<String, Object> b, Names n, Theme t, boolean legends, String season, String footRight, String dates) {
        BufferedImage img = new BufferedImage(PW, PH, BufferedImage.TYPE_INT_ARGB);
        Graphics2D g = gfx(img);
        posterBackground(g, t, PW, PH);
        String server = Json.str(b, "server") == null ? "" : Json.str(b, "server");
        season = season == null ? "?" : season;

        // title block (top 282): server name, then the sub line
        double bigSize = t.thunder ? 112 : 96;
        String big = up(server);
        Font bigF = fit(t.head(bigSize), big, 1000, 48);
        gold(g, t, big, bigF, 540, base(big, bigF, 282, bigSize), CENTER, 282, 282 + bigSize);
        String sub = up((legends ? "Final Standings · Season " : "The Pantheon · Season ") + season);
        Font subF = t.head(28, 6);
        text(g, sub, subF, t.accent2, 540, base(sub, subF, 282 + bigSize + 6, 28 * 1.45), CENTER);

        if (legends) {   // laurel season badge and the dates, top corners
            Color c = t.thunder ? hex("#f5b53a") : hex("#ffd14d");
            laurel(g, 30, 36, c);
            Font nf = t.head(48);
            text(g, season, nf, c, 30 + 60, base(season, nf, 36, 120), CENTER);
            Font hf = t.head(34);
            String hl = "HALL OF LEGENDS";
            float hb = base(hl, hf, 44, 34 * 1.45);
            blur(g, Color.BLACK, 8, 1, false, 0, lay(hl, hf).getOutline(AffineTransform.getTranslateInstance(PW - 40 - adv(hl, hf), hb + 2)));
            text(g, hl, hf, c, PW - 40, hb, RIGHT);
            Font df = t.body(600, 18, 1);
            text(g, dates, df, t.text, PW - 40, base(dates, df, 44 + 34 * 1.45, 18 * 1.45), RIGHT);
        }

        // the stack (430..1464): three blocks, space between
        List<Object> aura = Json.list(b, "aura"), titles = Json.list(b, "titles"), firsts = Json.list(b, "firsts");
        double hA = auraBlock(null, t, 40, 0, 1000, aura, legends ? "Final standing" : "Most Aura");
        double hT = titleGrid(null, t, n, 40, 0, titles);
        double hF = firstsBlock(null, t, n, 40, 0, firsts);
        double gap = Math.max(10, (1034 - hA - hT - hF) / 2);
        auraBlock(g, t, 40, 430, 1000, aura, legends ? "Final standing" : "Most Aura");
        titleGrid(g, t, n, 40, 430 + hA + gap, titles);
        firstsBlock(g, t, n, 40, 430 + hA + gap + hT + gap, firsts);

        footer(g, t, server, season, footRight);
        g.dispose();
        return img;
    }

    private static void footer(Graphics2D g, Theme t, String server, String season, String right) {
        double x = 40, w = 1000, top = PH - 22 - 58;
        g.setColor(t.edge);
        g.fillRect((int) x, (int) top, (int) w, 2);
        double mid = top + 2 + 12 + 22;   // centre of the content row
        double mw = mark(g, t, x, mid, t.logo != null ? 60 : 54);
        Font f = t.body(600, 18, 0);
        float fmg = text(g, "A FMG MOD", f, t.muted, x + mw + 16, base("A FMG MOD", f, mid - 13, 26), LEFT);
        float rw = text(g, right, f, t.muted, x + w, base(right, f, mid - 13, 26), RIGHT);
        String m = up(server + " · Season " + season);
        double left = x + mw + 16 + fmg + 16, rightEdge = x + w - rw - 16;
        Font mf = fit(t.head(24, 4), m, rightEdge - left, 14);
        text(g, m, mf, t.text, (left + rightEdge) / 2, base(m, mf, mid - 17, 34.8), CENTER);
    }

    // The Ascendant (Most Aura) podium; g == null measures only. Returns the block height.
    private static double auraBlock(Graphics2D g, Theme t, double x, double y, double w, List<Object> top, String small) {
        double padTop = 14, titleH = 30 * 1.45, podPad = 18;
        double colsW = w - 2 * podPad - 36, side = colsW / 3.25, mid = side * 1.25;
        Map<String, Object> first = top.size() > 0 ? Json.map(top.get(0)) : null;
        Map<String, Object> second = top.size() > 1 ? Json.map(top.get(1)) : null;
        Map<String, Object> third = top.size() > 2 ? Json.map(top.get(2)) : null;
        double h2 = pod(null, t, 0, 0, side, second, "2ND", false), h1 = pod(null, t, 0, 0, mid, first, "1ST", true),
            h3 = pod(null, t, 0, 0, side, third, "3RD", false);
        double podH = Math.max(h1, Math.max(h2, h3));
        double total = padTop + titleH + 10 + podH + podPad;
        if (g == null) return total;
        panel(g, t, x, y, w, total);
        sectitle(g, t, "The Ascendant", 30, small, x + w / 2, y + padTop, titleH);
        double bottom = y + padTop + titleH + 10 + podH;
        double cx = x + podPad;
        pod(g, t, cx, bottom - h2, side, second, "2ND", false);
        pod(g, t, cx + side + 18, bottom - h1, mid, first, "1ST", true);
        pod(g, t, cx + side + 18 + mid + 18, bottom - h3, side, third, "3RD", false);
        return total;
    }

    /** a section title: gold head text plus a small muted label */
    private static void sectitle(Graphics2D g, Theme t, String title, double size, String small, double cx, double top, double lineH) {
        String a = up(title);
        Font af = t.head(size);
        float aw = adv(a, af);
        Font sf = t.body(600, 17, 2);
        String s = small == null ? "" : up(small);
        float sw = s.isEmpty() ? 0 : adv(s, sf);
        double x0 = cx - (aw + (s.isEmpty() ? 0 : 14 + sw)) / 2;
        float ab = base(a, af, top, lineH);
        TextLayout l = lay(a, af);
        gold(g, t, a, af, x0, ab, LEFT, ab - l.getAscent(), ab + l.getDescent());
        if (!s.isEmpty()) text(g, s, sf, t.muted, x0 + aw + 14, base(s, sf, top, lineH), LEFT);
    }

    private static double pod(Graphics2D g, Theme t, double x, double y, double w, Map<String, Object> a, String rank, boolean first) {
        double border = first ? 2 : 0, padTop = first ? 8 : 14;
        double crownH = first ? 46 * .7 + 2 : 0;
        double rkH = 18 * 1.45, nmSize = first ? 50 : 40, nmH = nmSize * 1.1, cntH = 19 * 1.45;
        String name = a == null ? "—" : up(Json.str(a, "name"));
        List<String[]> chips = new ArrayList<>();
        if (a != null) for (String k : new String[]{"N", "R", "L", "M"}) chips.add(new String[]{k, num(Json.num(a, k, 0))});
        double innerW = w - 20 - 2 * border;
        double chipsH = a == null ? 0 : chipRows(null, t, 0, 0, innerW, chips);
        double h = border + padTop + crownH + rkH + 4 + nmH + 4 + (a == null ? 0 : cntH + 10 + chipsH) + 16 + border;
        if (g == null) return h;
        roundFill(g, rgba(0, 0, 0, first ? .4 : .28), x, y, w, h, t.rad);
        if (first) roundStroke(g, t.accent, x, y, w, h, t.rad, 2);
        double cx = x + w / 2, cy = y + border + padTop;
        if (first) { crown(g, cx - 23, cy, 46, t.accent); cy += crownH; }
        Font rf = t.body(700, 18, 2);
        text(g, rank, rf, t.muted, cx, base(rank, rf, cy, rkH), CENTER);
        cy += rkH + 4;
        Font nf = fit(t.head(nmSize), name, innerW, 20);
        text(g, name, nf, a == null ? t.muted : first ? t.accent : t.text, cx, base(name, nf, cy, nmH), CENTER);
        cy += nmH + 4;
        if (a != null) {
            long total = Math.round(Json.num(a, "total", 0));
            String cnt = num(total) + (total == 1 ? " achievement" : " achievements");
            Font cf = t.body(600, 19, 0);
            text(g, cnt, cf, t.text, cx, base(cnt, cf, cy, cntH), CENTER);
            cy += cntH + 10;
            chipRows(g, t, x + 10 + border, cy, innerW, chips);
        }
        return h;
    }

    /** N / R / L / M count chips, centred, wrapping like CSS flex-wrap; returns the height */
    private static double chipRows(Graphics2D g, Theme t, double x, double y, double w, List<String[]> chips) {
        Font lf = t.body(700, 15, 0), nf = t.body(700, 19, 0);
        double chipH = 4 + 2 + 19 * 1.45 + 2 + 4 - 4;   // ~35.5: CSS inline-flex box with 2 px border, 4 px padding
        List<List<double[]>> rows = new ArrayList<>();
        List<double[]> row = new ArrayList<>();
        double rowW = 0;
        for (int i = 0; i < chips.size(); i++) {
            double cw = 2 + 11 + adv(chips.get(i)[0], lf) + 6 + adv(chips.get(i)[1], nf) + 11 + 2;
            if (!row.isEmpty() && rowW + 6 + cw > w) { rows.add(row); row = new ArrayList<>(); rowW = 0; }
            rowW += (row.isEmpty() ? 0 : 6) + cw;
            row.add(new double[]{i, cw});
        }
        if (!row.isEmpty()) rows.add(row);
        double h = rows.size() * chipH + Math.max(0, rows.size() - 1) * 6;
        if (g == null) return h;
        double cy = y;
        for (List<double[]> r : rows) {
            double rw = -6;
            for (double[] c : r) rw += c[1] + 6;
            double cx = x + (w - rw) / 2;
            for (double[] c : r) {
                String[] chip = chips.get((int) c[0]);
                Color tc = TIER.get(chip[0]);
                RoundRectangle2D box = new RoundRectangle2D.Double(cx + 1, cy + 1, c[1] - 2, chipH - 2, chipH, chipH);
                g.setColor(rgba(0, 0, 0, .35));
                g.fill(box);
                g.setColor(tc);
                g.setStroke(new BasicStroke(2));
                g.draw(box);
                double tx = cx + 13;
                text(g, chip[0], lf, alpha(tc, .8), tx, base(chip[0], nf, cy, chipH) - 1, LEFT);
                tx += adv(chip[0], lf) + 6;
                text(g, chip[1], nf, tc, tx, base(chip[1], nf, cy, chipH), LEFT);
                cx += c[1] + 6;
            }
            cy += chipH + 6;
        }
        return h;
    }

    // the 4 RNGesus titles, 2 x 2; returns the grid height
    private static double titleGrid(Graphics2D g, Theme t, Names n, double x, double y, List<Object> titles) {
        double bw = (1000 - 18) / 2.0;
        double bh = 2 * t.edgew + 14 + 34 * 1.05 + 2 + 16 * 1.45 + 8 + 3 * (6 + 23 * 1.45 + 6) + 12;
        int rows = (titles.size() + 1) / 2;
        double h = rows * bh + Math.max(0, rows - 1) * 18;
        if (g == null) return h;
        for (int i = 0; i < titles.size(); i++) {
            titleBox(g, t, n, x + (i % 2) * (bw + 18), y + (i / 2) * (bh + 18), bw, bh, Json.map(titles.get(i)));
        }
        return h;
    }

    private static void titleBox(Graphics2D g, Theme t, Names n, double x, double y, double w, double h, Map<String, Object> ti) {
        panel(g, t, x, y, w, h);
        String id = Json.str(ti, "id"), stat = Json.str(ti, "stat");
        Color tc = TIER.get(letter(Json.str(ti, "tier")));
        double ix = x + t.edgew + 18, iw = w - 2 * t.edgew - 36, cy = y + t.edgew + 14;
        double tnH = 34 * 1.05;
        crown(g, ix, cy + (tnH - 21) / 2, 30, tc);
        String name = up(n.title(id));
        Font nf = fit(t.head(34), name, iw - 40, 18);
        text(g, name, nf, tc, ix + 40, base(name, nf, cy, tnH), LEFT);
        cy += tnH + 2;
        String desc = TITLE_DESC.getOrDefault(stat, n.deed(id));
        Font df = t.body(500, 16, .5);
        text(g, cut(desc, df, iw), df, t.muted, ix, base(desc, df, cy, 16 * 1.45), LEFT);
        cy += 16 * 1.45 + 8;
        List<String> holderList = Json.strings(ti.get("holders"));
        Set<String> holders = new HashSet<>(holderList);
        List<Object> rows = Json.list(ti, "rows");
        if (rows.isEmpty() && !holderList.isEmpty()) {   // holders known but no season ranking yet: show the holders
            rows = new ArrayList<>();
            for (String h0 : holderList) { Map<String, Object> r = new LinkedHashMap<>(); r.put("name", h0); rows.add(r); }
        }
        Font rf = t.body(600, 23, 0), nf2 = t.body(700, 23, 0);
        double rowH = 6 + 23 * 1.45 + 6, rx = x + t.edgew + 18 - 8, rw = iw + 16;
        if (rows.isEmpty()) {
            text(g, "No one yet", rf, t.muted, rx + 8 + 30 + 12, base("No one yet", rf, cy + 6, 23 * 1.45), LEFT);
            return;
        }
        for (int i = 0; i < Math.min(3, rows.size()); i++) {
            Map<String, Object> r = Json.map(rows.get(i));
            String who = Json.str(r, "name");
            boolean hl = who != null && holders.contains(who);
            if (hl) {
                g.setPaint(new GradientPaint((float) rx, 0, alpha(tc, .26), (float) (rx + rw), 0, alpha(tc, 0)));
                g.fill(new RoundRectangle2D.Double(rx, cy, rw, rowH, 12, 12));
            }
            float bl = base("1", rf, cy + 6, 23 * 1.45);
            text(g, String.valueOf(i + 1), nf2, t.muted, rx + 8, bl, LEFT);
            String val = r.get("value") == null ? "" : statValue(stat, Json.num(r, "value", 0));
            float vw = text(g, val, rf, hl ? tc : t.muted, rx + rw - 8, bl, RIGHT);
            double pw = rw - 16 - 30 - 12 - vw - 12;
            text(g, cut(who == null ? "?" : who, rf, pw), rf, hl ? Color.WHITE : t.text, rx + 8 + 30 + 12, bl, LEFT);
            cy += rowH;
        }
    }

    // Firsts of the Season: 3 medal boxes; returns the block height
    private static double firstsBlock(Graphics2D g, Theme t, Names n, double x, double y, List<Object> firsts) {
        double titleH = 24 * 1.45, boxH = 2 * t.edgew + 12 + Math.max(58, 21 * 1.05 + 13 * 1.45 + 3 + 18 * 1.45) + 12;
        double h = titleH + 8 + boxH;
        if (g == null) return h;
        String head = "FIRSTS OF THE SEASON";
        Font hf = t.head(24);
        float hb = base(head, hf, y, titleH);
        TextLayout hl = lay(head, hf);
        gold(g, t, head, hf, x + 500, hb, CENTER, hb - hl.getAscent(), hb + hl.getDescent());
        int count = Math.max(1, firsts.size());
        double bw = (1000 - 16 * (count - 1)) / count, by = y + titleH + 8;
        for (int i = 0; i < firsts.size(); i++) {
            Map<String, Object> f = Json.map(firsts.get(i));
            double bx = x + i * (bw + 16);
            panel(g, t, bx, by, bw, boxH);
            Color tc = TIER.get(letter(Json.str(f, "tier")));
            double mx = bx + t.edgew + 14, my = by + (boxH - 58) / 2;
            Ellipse2D medal = new Ellipse2D.Double(mx, my, 58, 58);
            blur(g, alpha(tc, .6), 16, 1, false, 0, medal);
            g.setColor(rgba(0, 0, 0, .5));
            g.fill(medal);
            g.setColor(tc);
            g.setStroke(new BasicStroke(4));
            g.draw(new Ellipse2D.Double(mx + 2, my + 2, 54, 54));
            Font mf = t.headBlack(22);
            text(g, "1st", mf, tc, mx + 29, base("1st", mf, my, 58), CENTER);
            double tx = mx + 58 + 12, tw = bx + bw - t.edgew - 14 - tx;
            double textH = 21 * 1.05 + 13 * 1.45 + 3 + 18 * 1.45, ty = by + (boxH - textH) / 2;
            String id = Json.str(f, "id");
            String name = up(n.title(id));
            Font nf = fit(t.head(21), name, tw, 13);
            text(g, name, nf, tc, tx, base(name, nf, ty, 21 * 1.05), LEFT);
            ty += 21 * 1.05;
            String desc = FIRST_DESC.getOrDefault(id, n.deed(id));
            Font df = t.body(500, 13, 0);
            text(g, cut(desc, df, tw), df, t.muted, tx, base(desc, df, ty, 13 * 1.45), LEFT);
            ty += 13 * 1.45 + 3;
            String who = Json.str(f, "player");
            if (who != null) {
                String line = who + " · day " + Json.str(f, "seasonDay");
                Font wf = t.body(700, 18, 0);
                text(g, cut(line, wf, tw), wf, t.text, tx, base(line, wf, ty, 18 * 1.45), LEFT);
            } else {
                Font wf = t.body(500, 18, 2);
                text(g, "UNCLAIMED", wf, t.muted, tx, base("UNCLAIMED", wf, ty, 18 * 1.45), LEFT);
            }
        }
        return h;
    }

    // ---- cards: achievement feed and title handoff --------------------------------------------------------------------
    static final int CW = 1200, CH = 630;

    private static Graphics2D cardShell(BufferedImage img, Theme t, String tier, int fate) {
        Graphics2D g = gfx(img);
        cardBackground(g, t, fate);
        Color tc = TIER.get(tier);
        double fw = switch (tier) { case "N" -> 3; case "R" -> 4; default -> 6; };
        double glow = switch (tier) { case "N" -> 0; case "R" -> 22; case "L" -> 40; default -> 54; };
        RoundRectangle2D frame = new RoundRectangle2D.Double(18 + fw / 2, 18 + fw / 2, CW - 36 - fw, CH - 36 - fw, t.rad * 2, t.rad * 2);
        if (glow > 0) blur(g, alpha(tc, .7), glow, 1, true, fw, frame);
        g.setColor(tc);
        g.setStroke(new BasicStroke((float) fw));
        g.draw(frame);
        boolean big = tier.equals("L") || tier.equals("M");
        if (big) {
            roundStroke(g, alpha(tc, .55), 32, 32, CW - 64, CH - 64, Math.max(0, t.rad - 4), 2);
            for (double[] p : new double[][]{{6, 6}, {1160, 6}, {6, 590}, {1160, 590}}) {
                Shape d = AffineTransform.getRotateInstance(Math.PI / 4, p[0] + 17, p[1] + 17)
                    .createTransformedShape(new Rectangle2D.Double(p[0], p[1], 34, 34));
                blur(g, tc, 18, 1, false, 0, d);
                g.setColor(tc);
                g.fill(d);
            }
        }
        gemSlot(g, tier, 70 + 125 - 115, 315 - 115, 230);
        return g;
    }

    /** the card's footer line: chicken, server · season · day · date */
    private static void cardFoot(Graphics2D g, Theme t, Map<String, Object> ev) {
        List<String> parts = new ArrayList<>();
        if (Json.str(ev, "server") != null) parts.add(Json.str(ev, "server"));
        if (Json.str(ev, "season") != null) parts.add("Season " + Json.str(ev, "season"));
        if (Json.str(ev, "seasonDay") != null) parts.add("Day " + Json.str(ev, "seasonDay"));
        if (ev.get("ms") != null) parts.add(date(Json.num(ev, "ms", 0), zone(ev)));
        String line = String.join(" · ", parts);
        double mw = mark(g, t, 350, 560 - 17, t.logo != null ? 40 : 34);
        Font f = t.body(600, 18, 0);
        text(g, cut(line, f, 770 - mw - 12), f, t.muted, 350 + mw + 12, base(line, f, 560 - 34, 34), LEFT);
    }

    /** top of the card body: tier line, big name, description, divider; returns the y after the divider */
    private static double cardHead(Graphics2D g, Theme t, Color tc, String tl, String name, double nameSize, String desc) {
        double y = 70;
        Font tf = t.body(800, 22, 6);
        text(g, up(tl), tf, tc, 350, base(up(tl), tf, y, 22 * 1.45), LEFT);
        y += 22 * 1.45 + 8;
        String an = up(name);
        Font af = fit(t.head(nameSize), an, 770, 36);
        text(g, an, af, t.text, 350, base(an, af, y, nameSize), LEFT);
        y += nameSize + 6;
        Font df = fit(t.italic(30), desc, 770, 22);
        text(g, cut(desc, df, 770), df, t.muted, 350, base(desc, df, y, 30 * 1.45), LEFT);
        y += 30 * 1.45 + 22;
        g.setPaint(new GradientPaint(350, 0, tc, 350 + 616, 0, alpha(tc, 0)));
        g.fillRect(350, (int) y, 616, 2);
        return y + 2 + 16;
    }

    /** an achievement unlock (feed) */
    static BufferedImage unlock(Map<String, Object> ev, Names n, Theme t) {
        String tier = letter(Json.str(ev, "tier"));
        Color tc = TIER.get(tier);
        BufferedImage img = new BufferedImage(CW, CH, BufferedImage.TYPE_INT_ARGB);
        Graphics2D g = cardShell(img, t, tier, CLOTHO);   // Clotho spins: a new achievement
        String id = Json.str(ev, "ach");
        String name = n.title(id);
        boolean first = Boolean.TRUE.equals(ev.get("first"));
        String tl = TIER_NAME.get(tier) + " achievement" + (first ? " · first this season" : "");
        double y = cardHead(g, t, tc, tl, name, name.length() > 12 ? 66 : 88, n.deed(id));
        Font ef = t.body(700, 18, 4);
        text(g, "EARNED BY", ef, t.muted, 350, base("EARNED BY", ef, y, 18 * 1.45), LEFT);
        y += 18 * 1.45;
        String pl = up(Json.str(ev, "player"));
        Font pf = fit(t.head(52), pl, 770, 26);
        text(g, pl, pf, t.text, 350, base(pl, pf, y, 52 * 1.05), LEFT);
        y += 52 * 1.05 + 4;
        Map<String, Object> item = Json.map(ev, "item");
        Font itf = t.body(500, 26, 0), ib = t.body(700, 26, 0);
        float ibase = base("with", itf, y, 26 * 1.45);
        if (Json.str(item, "type") != null) {
            String iname = n.item(Json.str(item, "type")), custom = Json.str(item, "custom");
            float x = 350;
            x += text(g, "with ", itf, t.text, x, ibase, LEFT);
            String shown = cut(iname, ib, 770 - (x - 350) - (custom == null ? 0 : 120));
            x += text(g, shown, ib, tc, x, ibase, LEFT);
            if (custom != null) text(g, cut(" “" + custom + "”", itf, 770 - (x - 350)), itf, t.text, x, ibase, LEFT);
        } else {
            text(g, "Character achievement", itf, t.muted, 350, ibase, LEFT);
        }
        cardFoot(g, t, ev);
        g.dispose();
        return img;
    }

    /** a title handoff (feed) */
    static BufferedImage handoff(Map<String, Object> ev, Names n, Theme t) {
        String tier = letter(Json.str(ev, "tier"));
        Color tc = TIER.get(tier);
        BufferedImage img = new BufferedImage(CW, CH, BufferedImage.TYPE_INT_ARGB);
        Graphics2D g = cardShell(img, t, tier, LACHESIS);   // Lachesis measures: a title changes hands
        String id = Json.str(ev, "ach"), stat = Json.str(ev, "stat");
        double y = cardHead(g, t, tc, "Title handoff", n.title(id), 66, TITLE_DESC.getOrDefault(stat, n.deed(id))) + 6;
        List<String> to = Json.strings(ev.get("to")), from = Json.strings(ev.get("from"));
        Font lf = t.body(700, 16, 4), vf = t.body(600, 22, 0);
        double sideH = 16 * 1.45 + 52 * 1.05 + 22 * 1.45;
        // new holder(s)
        String toName = up(String.join(", ", to));
        boolean hasFrom = !from.isEmpty();
        double maxW = hasFrom ? 400 : 770;
        Font pf = fit(t.head(52), toName, maxW, 24);
        String lbl = to.size() > 1 ? "NEW HOLDERS" : "NEW HOLDER";
        text(g, lbl, lf, t.muted, 350, base(lbl, lf, y, 16 * 1.45), LEFT);
        text(g, cut(toName, pf, maxW), pf, t.text, 350, base(toName, pf, y + 16 * 1.45, 52 * 1.05), LEFT);
        String val = statValue(stat, Json.num(ev, "value", 0));
        text(g, val, vf, t.muted, 350, base(val, vf, y + 16 * 1.45 + 52 * 1.05, 22 * 1.45), LEFT);
        if (hasFrom) {
            double sw = Math.max(Math.max(adv(lbl, lf), Math.min(maxW, adv(toName, pf))), adv(val, vf));
            double ax = 350 + sw + 26, ay = y + sideH / 2;
            Path2D arrow = new Path2D.Double();
            arrow.moveTo(ax, ay); arrow.lineTo(ax + 30, ay - 17); arrow.lineTo(ax + 30, ay + 17); arrow.closePath();
            g.setColor(tc);
            g.fill(arrow);
            double fx = ax + 30 + 26, fw = 1120 - fx;
            Composite old = g.getComposite();
            g.setComposite(AlphaComposite.getInstance(AlphaComposite.SRC_OVER, .7f));
            text(g, "TAKEN FROM", lf, t.muted, fx, base("TAKEN FROM", lf, y, 16 * 1.45), LEFT);
            String fromName = up(String.join(", ", from));
            Font ff = fit(t.head(40), fromName, fw, 20);
            text(g, cut(fromName, ff, fw), ff, t.text, fx, base(fromName, ff, y + 16 * 1.45, 52 * 1.05), LEFT);
            g.setComposite(old);
        }
        cardFoot(g, t, ev);
        g.dispose();
        return img;
    }

    static byte[] png(BufferedImage img) throws Exception {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        ImageIO.write(img, "png", out);
        return out.toByteArray();
    }
}
