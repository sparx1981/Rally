package com.paperrally.pad;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.hardware.usb.UsbConstants;
import android.hardware.usb.UsbDevice;
import android.hardware.usb.UsbDeviceConnection;
import android.hardware.usb.UsbEndpoint;
import android.hardware.usb.UsbInterface;
import android.hardware.usb.UsbManager;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.SystemClock;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.Window;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;

/**
 * Shakes a game controller. The game says how strongly, many times a second; a thread of its own passes that on.
 *
 * Two ways: a controller that has told Android about its motors is asked through Android. A Razer Kishi has not, so the
 * game speaks to it over USB, as Razer's own app does. Only frames of "play this much" are ever sent, never a setting.
 * What the messages look like is known from work others published on the Kishi V3 Pro; the Ultra is of the same family.
 * Everything is caught: whatever goes wrong here, the game carries on without feedback.
 *
 * The controller must never be hurried. Taking a part of it makes Android tell the game that it has gone and come back; the
 * game then asked again, two threads of messages ran side by side, and a controller given twice what it can play seized up,
 * buttons and all. So there is one beat, frames are never sent faster than they last, answers are fetched as they come, and
 * no more is sent while they stay away.
 *
 * It also has ears of its own. What the player presses is heard here as it comes in at the app's window, before the engine
 * gets to it, so that the game can tell when the engine no longer listens, and can go by these presses instead.
 *
 * The same class is in Paper Racers: a fix made here is wanted there too, and the other way round.
 */
public final class PadMotor {
    private static final int RAZER = 0x1532;
    private static final int TICK = 30;       // milliseconds of shaking in one message
    private static final int OWED = 3;        // answers still to come, at most: then it is given a rest
    private static final int LOST = 250;      // milliseconds without any: those are not coming any more
    private static final int GIVE_UP = 1500;  // and after this long it is let go
    private static final String ASK = "com.paperrally.pad.USB";

    // What state() answers.
    public static final int NOTHING = 0, ANDROID = 1, ASKED = 2, REFUSED = 3, STREAM = 4, REPORT = 5, SILENT = 6;

    private static volatile int state = NOTHING;
    private static volatile int low, high;
    private static volatile long told;        // when the game last said how much
    private static final StringBuilder log = new StringBuilder();
    private static final long born = SystemClock.uptimeMillis();

    // How a Razer controller is spoken to: whichever answers, its streaming part, its plain part, or not at all.
    public static final int ANY = 0, BY_STREAM = 1, BY_REPORT = 2, NOT = 3;
    private static volatile int way = ANY;
    private static volatile boolean mayAsk;
    private static final Runnable LOOK = PadMotor::look, STOP = PadMotor::letGo, BEAT = PadMotor::tick, ANSWERED = PadMotor::answered;

    private static Context context;
    private static Handler hand;
    private static final List<Vibrator> motors = new ArrayList<>();
    private static int shaking = -1;
    private static long until;

    private static UsbDeviceConnection usb;
    private static UsbInterface part;
    private static UsbEndpoint out, in;
    private static int number = 0x1F, failed, sentLow = -1, sentHigh = -1;
    private static String opened = "";        // the device in use, as Android calls it: a new name each time it is plugged in
    private static Thread reader;
    private static volatile boolean reading;
    private static volatile int owed, frames, answers, resting;
    private static volatile long heard;       // when the last answer came
    private static long due, restFrom;
    private static long askedAt;
    private static String askedFor = "";

    // What the controller is doing, as heard at the window. The buttons are numbered as the engine numbers them.
    private static final int[] KEYS = {KeyEvent.KEYCODE_BUTTON_A, KeyEvent.KEYCODE_BUTTON_B, KeyEvent.KEYCODE_BUTTON_X, KeyEvent.KEYCODE_BUTTON_Y,
        KeyEvent.KEYCODE_BUTTON_SELECT, KeyEvent.KEYCODE_BUTTON_MODE, KeyEvent.KEYCODE_BUTTON_START, KeyEvent.KEYCODE_BUTTON_THUMBL,
        KeyEvent.KEYCODE_BUTTON_THUMBR, KeyEvent.KEYCODE_BUTTON_L1, KeyEvent.KEYCODE_BUTTON_R1, KeyEvent.KEYCODE_DPAD_UP,
        KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT};
    private static volatile int held, hat, stick = 127, heardAt, moves;       // `heardAt` counts whatever comes in, `moves` what the game goes by
    private static boolean listening;

    private PadMotor() {}

    // --- ears -----------------------------------------------------------------------------------

    /** Listen at the app's window. Everything is passed on just as it came. */
    public static synchronized void listenAt(final Activity app) {
        if (listening || app == null) return;
        listening = true;
        app.runOnUiThread(() -> {
            try {
                final Window w = app.getWindow();
                final Window.Callback to = w.getCallback();
                w.setCallback((Window.Callback) Proxy.newProxyInstance(PadMotor.class.getClassLoader(), new Class<?>[] {Window.Callback.class}, (p, what, with) -> {
                    try {
                        overhear(what.getName(), with);
                    } catch (Throwable e) {
                        // nobody else's concern
                    }
                    try {
                        return what.invoke(to, with);
                    } catch (InvocationTargetException e) {
                        throw e.getCause();
                    }
                }));
                note("listening at the window");
            } catch (Throwable e) {
                note("listenAt: " + e);
            }
        });
    }

    private static void overhear(String what, Object[] with) {
        if (with == null || with.length != 1) return;
        if (what.equals("dispatchKeyEvent")) {
            KeyEvent e = (KeyEvent) with[0];
            if (e.getRepeatCount() > 0) return;
            for (int k = 0; k < KEYS.length; k++) {
                if (KEYS[k] != e.getKeyCode()) continue;
                held = e.getAction() == KeyEvent.ACTION_DOWN ? held | 1 << k : held & ~(1 << k);
                heardAt++;
                moves++;
            }
        } else if (what.equals("dispatchGenericMotionEvent")) {
            MotionEvent e = (MotionEvent) with[0];
            if (!e.isFromSource(InputDevice.SOURCE_JOYSTICK)) return;
            float x = e.getAxisValue(MotionEvent.AXIS_X);
            float go = Math.max(e.getAxisValue(MotionEvent.AXIS_RTRIGGER), e.getAxisValue(MotionEvent.AXIS_GAS));
            float stop = Math.max(e.getAxisValue(MotionEvent.AXIS_LTRIGGER), e.getAxisValue(MotionEvent.AXIS_BRAKE));
            float side = e.getAxisValue(MotionEvent.AXIS_HAT_X), up = e.getAxisValue(MotionEvent.AXIS_HAT_Y);
            hat = (up < -0.5f ? 1 << 11 : 0) | (up > 0.5f ? 1 << 12 : 0) | (side < -0.5f ? 1 << 13 : 0) | (side > 0.5f ? 1 << 14 : 0);
            int was = stick;
            stick = Math.round((x + 1f) * 127f) & 255 | (Math.round(go * 255f) & 255) << 8 | (Math.round(stop * 255f) & 255) << 16;
            if (stick != was) moves++;
            heardAt++;
        } else if (what.equals("onWindowFocusChanged")) {
            note("the window " + (Boolean.TRUE.equals(with[0]) ? "has" : "has lost") + " the focus");
        }
    }

    /** How many presses and moves have come in at the window. */
    public static int heard() {
        return heardAt;
    }

    /** And how many of those the game goes by. */
    public static int moves() {
        return moves;
    }

    /** The buttons held down, one bit each. */
    public static int buttons() {
        return held | hat;
    }

    /** Left stick sideways (0 to 254, 127 in the middle), right trigger and left trigger (0 to 255), one byte each. */
    public static int sticks() {
        return stick;
    }

    /** Look for a controller. `ask` is whether Android may put up its question about using the USB device; `by` is the way. */
    public static synchronized void start(Context from, boolean ask, int by) {
        try {
            context = from.getApplicationContext();
            if (hand == null) {
                HandlerThread t = new HandlerThread("PadMotor");
                t.start();
                hand = new Handler(t.getLooper());
            }
            mayAsk = ask;
            boolean changed = by != way;
            way = by;
            hand.removeCallbacks(LOOK);
            hand.removeCallbacks(STOP);
            if (changed) hand.post(STOP);
            hand.post(LOOK);
        } catch (Throwable e) {
            note("start: " + e);
        }
    }

    /** Let go of everything, so that other apps can have the controller. */
    public static synchronized void stop() {
        if (hand == null) return;
        hand.removeCallbacks(LOOK);
        hand.removeCallbacks(STOP);
        hand.post(STOP);
    }

    private static void letGo() {
        low = high = 0;
        hand.removeCallbacks(BEAT);
        hand.removeCallbacks(ANSWERED);
        drop();
        quiet();
        motors.clear();
        state = NOTHING;
    }

    /** Something the game wants in the report. */
    public static void mark(String s) {
        note(s);
    }

    /** How strongly to shake from now on: the slow heavy motor and the quick light one, 0 to 255 each. */
    public static void level(int heavy, int light) {
        low = Math.max(0, Math.min(255, heavy));
        high = Math.max(0, Math.min(255, light));
        told = SystemClock.uptimeMillis();
    }

    public static int state() {
        return state;
    }

    public static String report() {
        synchronized (log) {
            return log + "heard " + heardAt + " presses and moves, frames " + frames + ", answers " + answers + ", rests " + resting + ", now " + (SystemClock.uptimeMillis() - born) / 1000 + " s";
        }
    }

    private static void note(String s) {
        synchronized (log) {
            if (log.length() > 9000) log.delete(1500, 4500);      // the beginning and the latest matter most
            log.append((SystemClock.uptimeMillis() - born) / 100 / 10f).append(' ').append(s).append('\n');
        }
    }

    // --- finding it -----------------------------------------------------------------------------

    private static void look() {
        try {
            if (usb != null && (state == STREAM || state == REPORT)) {
                UsbManager has = (UsbManager) context.getSystemService(Context.USB_SERVICE);
                if (has.getDeviceList().containsKey(opened)) {      // Android has only counted its parts anew
                    note("still the same one");
                    beat(0);
                    return;
                }
            }
            hand.removeCallbacks(BEAT);
            hand.removeCallbacks(ANSWERED);
            drop();
            motors.clear();
            note("Android " + Build.VERSION.RELEASE + ", " + Build.MODEL);
            for (int id : InputDevice.getDeviceIds()) {
                InputDevice d = InputDevice.getDevice(id);
                if (d == null || (d.getSources() & InputDevice.SOURCE_GAMEPAD) != InputDevice.SOURCE_GAMEPAD) continue;
                Vibrator v = d.getVibrator();
                boolean can = v != null && v.hasVibrator();
                note(String.format("pad %s %04x:%04x motor %s", d.getName(), d.getVendorId(), d.getProductId(), can));
                if (can && !d.isVirtual()) motors.add(v);
            }
            if (!motors.isEmpty()) {
                state = ANDROID;
                beat(0);
                return;
            }
            state = NOTHING;
            if (way == NOT) return;
            UsbManager m = (UsbManager) context.getSystemService(Context.USB_SERVICE);
            if (m == null) return;
            for (UsbDevice d : m.getDeviceList().values()) {
                note(String.format("usb %04x:%04x %s", d.getVendorId(), d.getProductId(), d.getProductName()));
                if (d.getVendorId() != RAZER) continue;
                if (m.hasPermission(d)) {
                    open(m, d);
                } else if (mayAsk) {
                    state = ASKED;
                    askedAt = SystemClock.uptimeMillis();
                    askedFor = d.getDeviceName();
                    int flags = Build.VERSION.SDK_INT >= 31 ? PendingIntent.FLAG_MUTABLE : 0;
                    m.requestPermission(d, PendingIntent.getBroadcast(context, 0, new Intent(ASK).setPackage(context.getPackageName()), flags));
                    hand.postDelayed(ANSWERED, 500);
                } else {
                    state = REFUSED;
                    note("not allowed to use it yet");
                }
                return;
            }
        } catch (Throwable e) {
            note("look: " + e);
        }
    }

    private static void answered() {
        try {
            UsbManager m = (UsbManager) context.getSystemService(Context.USB_SERVICE);
            UsbDevice d = m.getDeviceList().get(askedFor);
            if (d != null && m.hasPermission(d)) {
                open(m, d);
            } else if (d != null && SystemClock.uptimeMillis() - askedAt < 45000) {
                hand.postDelayed(ANSWERED, 500);
            } else {
                state = REFUSED;
                note("not allowed to use it");
            }
        } catch (Throwable e) {
            note("answered: " + e);
        }
    }

    /** The part of the controller that takes feedback. The parts that send its buttons are left alone. */
    private static void open(UsbManager m, UsbDevice d) {
        UsbInterface stream = null, named = null, third = null;
        for (int k = 0; k < d.getInterfaceCount(); k++) {
            UsbInterface f = d.getInterface(k);
            int ins = 0, outs = 0;
            for (int e = 0; e < f.getEndpointCount(); e++) {
                if (f.getEndpoint(e).getDirection() == UsbConstants.USB_DIR_IN) ins++;
                else outs++;
            }
            String name = f.getName() == null ? "" : f.getName();
            note(String.format("part %d class %d/%d/%d in %d out %d '%s'", f.getId(), f.getInterfaceClass(), f.getInterfaceSubclass(), f.getInterfaceProtocol(), ins, outs, name));
            if (name.contains("HD Haptics") && ins > 0 && outs > 0) stream = f;
            if (f.getInterfaceClass() == UsbConstants.USB_CLASS_HID && f.getId() != 0 && ins == 0 && outs > 0) {
                if (name.startsWith("Razer Protocol2.5")) named = f;
                else if (third == null || f.getId() == 3) third = f;
            }
        }
        usb = m.openDevice(d);
        opened = d.getDeviceName();
        if (usb == null) {
            note("it would not open");
            state = SILENT;
            return;
        }
        if (stream != null && way != BY_REPORT && claim(stream)) {
            for (int e = 0; e < stream.getEndpointCount(); e++) {
                UsbEndpoint p = stream.getEndpoint(e);
                if (p.getDirection() == UsbConstants.USB_DIR_IN) in = p;
                else out = p;
            }
            byte[] reply = new byte[64];
            int got = frame(0, 0) ? usb.bulkTransfer(in, reply, reply.length, 60) : -1;
            note("stream answers " + got + ": " + hex(reply, got));
            if (got > 0) {
                state = STREAM;
                listen();
                beat(0);
                return;
            }
            usb.releaseInterface(stream);
            part = null;
        }
        UsbInterface plain = named != null ? named : third;
        if (plain != null && way != BY_STREAM && claim(plain)) {
            part = plain;
            for (int t : new int[] {0x1F, 0x3F, 0xFF, 0x9F, 0x00}) {
                number = t;
                int sent = feature(0, 0);
                byte[] reply = new byte[90];
                SystemClock.sleep(6);
                int got = usb.controlTransfer(0xA1, 0x01, 0x0300, plain.getId(), reply, reply.length, 100);
                note(String.format("report as %02x: sent %d, back %d, says %02x", t, sent, got, reply[0]));
                if (sent == 90 && got > 0 && reply[0] == 2) {
                    state = REPORT;
                    beat(0);
                    return;
                }
            }
            usb.releaseInterface(plain);
        }
        note("nothing in it took a message");
        drop();
        state = SILENT;
    }

    private static boolean claim(UsbInterface f) {
        boolean ok = usb.claimInterface(f, false) || usb.claimInterface(f, true);
        note("took part " + f.getId() + " " + ok);
        if (ok) part = f;
        return ok;
    }

    private static void drop() {
        try {
            reading = false;
            if (reader != null) reader.join(400);
            if (usb != null) {
                if (part != null) usb.releaseInterface(part);
                usb.close();
                note("let go after " + frames + " frames and " + answers + " answers");
            }
        } catch (Throwable e) {
            note("drop: " + e);
        }
        reader = null;
        usb = null;
        part = null;
        in = out = null;
        opened = "";
        failed = owed = 0;
        due = restFrom = 0;
        sentLow = sentHigh = -1;
    }

    /** Its answers are fetched the moment they are there. Left lying, they would fill it up. */
    private static void listen() {
        final UsbDeviceConnection from = usb;
        final UsbEndpoint at = in;
        reading = true;
        owed = 0;
        heard = SystemClock.uptimeMillis();
        reader = new Thread(() -> {
            byte[] reply = new byte[64];
            int shown = 0;
            while (reading) {
                int got = from.bulkTransfer(at, reply, reply.length, 120);
                if (got > 0) {
                    owed = Math.max(0, owed - 1);
                    heard = SystemClock.uptimeMillis();
                    answers++;
                    if (shown++ < 3) note("answer " + hex(reply, got));
                } else {
                    SystemClock.sleep(2);
                }
            }
        }, "PadAnswers");
        reader.start();
    }

    private static String hex(byte[] b, int n) {
        StringBuilder t = new StringBuilder();
        for (int k = 0; k < Math.min(n, 24); k++) t.append(String.format("%02x", b[k]));
        return t.toString();
    }

    // --- shaking --------------------------------------------------------------------------------

    /** The one and only beat: asking for it again moves it, and never adds another. */
    private static void beat(long in) {
        hand.removeCallbacks(BEAT);
        hand.postDelayed(BEAT, in);
    }

    private static void tick() {
        try {
            long now = SystemClock.uptimeMillis();
            boolean fresh = now - told < 200;      // the game has stopped, or is busy: so does the shaking
            int l = fresh ? low : 0, h = fresh ? high : 0;
            if (state == ANDROID) {
                buzz(l, h, now);
            } else if (state == STREAM) {
                boolean want = l + h > 0 || sentLow + sentHigh > 0;
                if (owed > OWED) {
                    if (restFrom == 0) {
                        restFrom = now;
                        resting++;
                    }
                    if (now - Math.max(heard, restFrom) > LOST) {
                        owed = 0;
                        restFrom = 0;
                        if (now - heard > GIVE_UP) {
                            note("it stopped answering");
                            drop();
                            state = SILENT;
                            return;
                        }
                    }
                } else if (now >= due && want) {
                    if (sentLow + sentHigh <= 0) heard = now;      // after a silence the wait for answers begins again
                    restFrom = 0;
                    due = now + TICK;
                    if (frame(l, h)) {
                        failed = 0;
                        owed++;
                        frames++;
                    } else {
                        failed++;
                    }
                    sentLow = l;
                    sentHigh = h;
                }
            } else if (state == REPORT) {
                boolean still = l + h == 0;
                if ((still ? sentLow + sentHigh != 0 : Math.abs(l - sentLow) + Math.abs(h - sentHigh) > 9) && now >= due) {
                    due = now + 45;
                    failed = feature(l, h) == 90 ? 0 : failed + 1;
                    frames++;
                    sentLow = l;
                    sentHigh = h;
                }
            } else {
                return;
            }
            if (failed > 6) {
                note("it takes no more messages");
                drop();
                state = SILENT;
                return;
            }
            now = SystemClock.uptimeMillis();
            beat(state == STREAM && due > now ? due - now : state == STREAM ? 6 : TICK);
        } catch (Throwable e) {
            note("tick: " + e);
            drop();
            state = SILENT;
        }
    }

    private static void buzz(int l, int h, long now) {
        int want = Math.min(255, Math.max(l, h * 3 / 4));
        if (want < 4) {
            if (shaking > 0) quiet();
            return;
        }
        if (Math.abs(want - shaking) < 14 && now < until - 45) return;
        for (Vibrator v : motors) v.vibrate(VibrationEffect.createOneShot(160, want));
        shaking = want;
        until = now + 160;
    }

    private static void quiet() {
        for (Vibrator v : motors) v.cancel();
        shaking = 0;
    }

    /** One 30 ms frame for a controller with the streaming part: per motor how strong and how fast, packed bit by bit. */
    private static boolean frame(int l, int h) {
        byte[] b = new byte[20];
        b[0] = 2;
        b[1] = 19;
        b[3] = 1;
        b[4] = 0x0E;
        int at = 5 * 8;
        at = bits(b, at, TICK, 7);
        int[] strong = {l * 63 / 255, h * 63 / 255}, fast = {10, 35};
        if (l == 0 || h == 0) {      // one motor alone is felt better on both sides
            int k = l == 0 ? 1 : 0;
            strong[1 - k] = strong[k];
            fast[1 - k] = fast[k];
        }
        for (int c = 0; c < 2; c++) {
            at = bits(b, at, 1, 1);
            for (int q = 0; q < 4; q++) {
                at = bits(b, at, strong[c], 6);
                at = bits(b, at, fast[c], 7);
            }
            at = bits(b, at, 0, 2);
        }
        return usb.bulkTransfer(out, b, b.length, 100) == b.length;
    }

    private static int bits(byte[] b, int at, int value, int n) {
        for (int k = n - 1; k >= 0; k--, at++) {
            if ((value >> k & 1) != 0) b[at >> 3] |= (byte) (0x80 >> (at & 7));
        }
        return at;
    }

    /** The same for a controller that takes it as a 90 byte report: it goes on until told otherwise. */
    private static int feature(int l, int h) {
        byte[] b = new byte[90];
        b[1] = (byte) number;
        b[5] = 65;
        b[6] = 0x16;
        b[7] = 0x0E;
        b[8] = 1;
        bits(b, 10 * 8 + 7, l, 8);
        bits(b, 11 * 8 + 7, h, 8);
        byte sum = 0;
        for (int k = 2; k < 88; k++) sum ^= b[k];
        b[88] = sum;
        return usb.controlTransfer(0x21, 0x09, 0x0300, part.getId(), b, b.length, 100);
    }
}
