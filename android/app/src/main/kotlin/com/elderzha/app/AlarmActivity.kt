package com.elderzha.app

import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.text.Spannable
import android.text.SpannableStringBuilder
import android.text.style.ForegroundColorSpan
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.io.File
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.concurrent.thread

class AlarmActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Same stable window flags as the working build — just adds
        // status/nav bar hiding for a true edge-to-edge look.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            )
        }
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON
        )

        // Hide status + nav bars for edge-to-edge full screen (visual only)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.setDecorFitsSystemWindows(false)
                window.insetsController?.hide(
                    android.view.WindowInsets.Type.statusBars() or
                        android.view.WindowInsets.Type.navigationBars()
                )
            } else {
                @Suppress("DEPRECATION")
                window.decorView.systemUiVisibility = (
                    View.SYSTEM_UI_FLAG_FULLSCREEN or
                        View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                        View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                        View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                        View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    )
            }
        } catch (_: Exception) {
            // If anything goes wrong, fall back silently — alarm still shows
        }

        val title = intent.getStringExtra(EXTRA_TITLE) ?: "ElderZha reminder"
        val notes = intent.getStringExtra(EXTRA_NOTES) ?: ""
        val imageUrl = intent.getStringExtra(EXTRA_IMAGE_URL) ?: ""
        val soundUrl = intent.getStringExtra(EXTRA_SOUND_URL) ?: ""
        val playSound = intent.getBooleanExtra(EXTRA_PLAY_SOUND, true)
        val notificationId = intent.getIntExtra(EXTRA_NOTIFICATION_ID, 0)

        try {
            setContentView(buildView(title, notes, imageUrl, soundUrl, notificationId))
        } catch (_: Exception) {
            // Safety net — if the themed layout ever throws, fall back to a
            // minimal screen so the alarm still shows and can be dismissed.
            setContentView(buildFallbackView(title, notificationId))
        }

        if (playSound) {
            AlarmSoundService.start(this, notificationId, soundUrl, title, notes, imageUrl)
        }
    }

    // ── Theme resolution ──────────────────────────────────────────────────
    private data class Theme(
        val bgTop: Int,
        val bgBottom: Int,
        val accentA: Int,
        val accentB: Int,
        val emoji: String,
        val friend: String,      // "Your Food Friend"
        val headA: String,       // first headline line (white)
        val headB: String,       // second headline line (yellow)
        val body: String,        // big friendly question / message (may be empty)
        val showTitle: Boolean,  // show the alarm's own title as the message
        val okLabel: String,
    )

    private fun resolveTheme(title: String): Theme {
        val t = title.lowercase()
        // Medicine alarms are titled "… Morning Before Food", "… Noon After
        // Food" etc. — they contain "food", so spot medicine FIRST or they
        // would show the meal screen.
        val isMed = t.contains("before food") || t.contains("after food") ||
            t.contains("medic") || t.contains("tablet") || t.contains("dose") ||
            t.contains("pill") || t.contains("💊")
        return when {
            !isMed && (t.contains("food") || t.contains("breakfast") ||
                t.contains("lunch") || t.contains("dinner") || t.contains("meal")) -> {
                val meal = when {
                    t.contains("breakfast") -> "breakfast"
                    t.contains("lunch") -> "lunch"
                    t.contains("dinner") -> "dinner"
                    else -> "meal"
                }
                Theme(
                    bgTop = 0xFF0B2A15.toInt(), bgBottom = 0xFF1B5E20.toInt(),
                    accentA = 0xFFFFCC01.toInt(), accentB = 0xFF4CAF50.toInt(),
                    emoji = "🍽️",
                    friend = "Your Food Friend",
                    headA = "Your food friend",
                    headB = "is here 😊",
                    body = if (meal == "meal") "It's mealtime!\nHave you had your meal?"
                           else "It's ${meal}time!\nHave you had your meal?",
                    showTitle = false,
                    okLabel = "😊  Yes, I've eaten",
                )
            }
            t.contains("birthday") -> Theme(
                bgTop = 0xFF241300.toInt(), bgBottom = 0xFF4E2A00.toInt(),
                accentA = 0xFFFFCC01.toInt(), accentB = 0xFFFF5722.toInt(),
                emoji = "🎂",
                friend = "Your Family Friend",
                headA = "A special day",
                headB = "is here 🎉",
                body = "", showTitle = true,
                okLabel = "Got it, will wish them!",
            )
            t.contains("anniversary") -> Theme(
                bgTop = 0xFF241300.toInt(), bgBottom = 0xFF4E2A00.toInt(),
                accentA = 0xFFFFCC01.toInt(), accentB = 0xFFE91E63.toInt(),
                emoji = "💍",
                friend = "Your Family Friend",
                headA = "A special day",
                headB = "is here 💖",
                body = "", showTitle = true,
                okLabel = "Got it, happy anniversary!",
            )
            isMed -> {
                val hour = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY)
                val part = when {
                    t.contains("morning") -> 0
                    t.contains("afternoon") || t.contains("noon") -> 1
                    t.contains("night") || t.contains("evening") -> 2
                    hour < 12 -> 0
                    hour < 17 -> 1
                    else -> 2
                }
                val greet = when (part) {
                    0 -> "Good morning! \u2600\uFE0F"
                    1 -> "Good afternoon! \uD83C\uDF24\uFE0F"
                    else -> "Good evening! \uD83C\uDF19"
                }
                Theme(
                    bgTop = 0xFF160A33.toInt(), bgBottom = 0xFF2D1B69.toInt(),
                    accentA = 0xFFFFCC01.toInt(), accentB = 0xFFFF9500.toInt(),
                    emoji = "💊",
                    friend = "Your Health Friend",
                    headA = greet,
                    headB = "Medicine time \uD83D\uDC8A",
                    body = "Have you taken\nyour medicine?",
                    showTitle = false,
                    okLabel = "\uD83D\uDE0A  Yes, I've taken it",
                )
            }
            // Custom/general reminders: show the reminder's own words.
            else -> Theme(
                bgTop = 0xFF1A1726.toInt(), bgBottom = 0xFF2A2438.toInt(),
                accentA = 0xFFFFCC01.toInt(), accentB = 0xFF9491A8.toInt(),
                emoji = "⏰",
                friend = "Your Reminder Friend",
                headA = "Your reminder",
                headB = "is here 😊",
                body = "", showTitle = true,
                okLabel = "Got it, thanks!",
            )
        }
    }

    /** One yellow "spark" ray beside the icon. */
    private fun ray(rot: Float): View = View(this).apply {
        background = GradientDrawable().apply {
            setColor(0xFFFFCC01.toInt())
            cornerRadius = dp(3).toFloat()
        }
        rotation = rot
    }

    // ── Themed full-bleed layout ────────────────────────────────────────────
    private fun buildView(title: String, notes: String, imageUrl: String, soundUrl: String, notificationId: Int): ViewGroup {
        val theme = resolveTheme(title)
        val match = ViewGroup.LayoutParams.MATCH_PARENT
        val wrap = ViewGroup.LayoutParams.WRAP_CONTENT

        val root = FrameLayout(this).apply {
            layoutParams = ViewGroup.LayoutParams(match, match)
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(theme.bgTop, theme.bgBottom),
            )
        }

        val scroll = ScrollView(this).apply { isFillViewport = true }

        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(48), dp(24), dp(32))
        }

        // Date
        col.addView(TextView(this).apply {
            text = SimpleDateFormat("EEEE d MMMM", Locale.ENGLISH)
                .format(Date()).uppercase()
            textSize = 15f
            letterSpacing = 0.04f
            setTextColor(Color.argb(170, 255, 255, 255))
            gravity = Gravity.CENTER
        })

        // Live time
        col.addView(TextView(this).apply {
            text = SimpleDateFormat("HH:mm", Locale.ENGLISH).format(Date())
            textSize = 76f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            includeFontPadding = false
        }, LinearLayout.LayoutParams(match, wrap).apply {
            topMargin = dp(4); bottomMargin = dp(18)
        })

        // Icon tile with spark rays either side
        val iconBox = FrameLayout(this)
        iconBox.addView(TextView(this).apply {
            text = theme.emoji
            textSize = 58f
            gravity = Gravity.CENTER
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(theme.accentA, theme.accentB),
            ).apply { cornerRadius = dp(30).toFloat() }
        }, FrameLayout.LayoutParams(dp(124), dp(124), Gravity.CENTER))
        // left rays
        for ((top, rot, left) in listOf(
            Triple(18, 38f, 8), Triple(58, 0f, 0), Triple(98, -38f, 8),
        )) {
            iconBox.addView(ray(rot), FrameLayout.LayoutParams(dp(26), dp(5),
                Gravity.TOP or Gravity.LEFT).apply { topMargin = dp(top); leftMargin = dp(left) })
        }
        // right rays
        for ((top, rot, right) in listOf(
            Triple(18, -38f, 8), Triple(58, 0f, 0), Triple(98, 38f, 8),
        )) {
            iconBox.addView(ray(rot), FrameLayout.LayoutParams(dp(26), dp(5),
                Gravity.TOP or Gravity.RIGHT).apply { topMargin = dp(top); rightMargin = dp(right) })
        }
        col.addView(iconBox, LinearLayout.LayoutParams(dp(300), dp(124)).apply {
            gravity = Gravity.CENTER_HORIZONTAL
        })

        // "ElderZha • Your Food Friend"
        col.addView(TextView(this).apply {
            val brand = SpannableStringBuilder("ElderZha  •  ${theme.friend}")
            brand.setSpan(ForegroundColorSpan(0xFFFFCC01.toInt()), 5, 8, Spannable.SPAN_EXCLUSIVE_EXCLUSIVE)
            text = brand
            textSize = 19f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }, LinearLayout.LayoutParams(match, wrap).apply { topMargin = dp(16) })

        // Optional custom alarm image
        if (imageUrl.isNotBlank()) {
            val image = ImageView(this).apply {
                scaleType = ImageView.ScaleType.CENTER_CROP
                background = GradientDrawable().apply {
                    setColor(Color.argb(30, 255, 255, 255))
                    cornerRadius = dp(18).toFloat()
                }
                clipToOutline = true
            }
            col.addView(image, LinearLayout.LayoutParams(match, dp(130)).apply { topMargin = dp(16) })
            loadImage(imageUrl, image)
        }

        // Big headline — two lines, second in yellow
        col.addView(TextView(this).apply {
            val head = SpannableStringBuilder("${theme.headA}\n${theme.headB}")
            head.setSpan(ForegroundColorSpan(0xFFFFCC01.toInt()),
                theme.headA.length + 1, head.length, Spannable.SPAN_EXCLUSIVE_EXCLUSIVE)
            text = head
            textSize = 38f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setLineSpacing(0f, 1.05f)
        }, LinearLayout.LayoutParams(match, wrap).apply { topMargin = dp(18) })

        // Friendly message: the question for food/medicine, the alarm's own
        // words for everything else.
        val message = if (theme.showTitle) title else theme.body
        col.addView(TextView(this).apply {
            text = message
            textSize = 25f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setLineSpacing(0f, 1.15f)
        }, LinearLayout.LayoutParams(match, wrap).apply { topMargin = dp(18) })

        // "Before food" / "After food" pill for medicine alarms
        val lowAll = (title + " " + notes).lowercase()
        val foodChip = when {
            theme.friend != "Your Health Friend" -> ""
            lowAll.contains("before food") -> "\uD83C\uDF7D\uFE0F  Take it BEFORE food"
            lowAll.contains("after food") -> "\uD83C\uDF7D\uFE0F  Take it AFTER food"
            else -> ""
        }
        if (foodChip.isNotEmpty()) {
            col.addView(TextView(this).apply {
                text = foodChip
                textSize = 18f
                setTextColor(0xFF1A1726.toInt())
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                setPadding(dp(18), dp(10), dp(18), dp(10))
                background = GradientDrawable().apply {
                    setColor(0xFFFFCC01.toInt())
                    cornerRadius = dp(22).toFloat()
                }
            }, LinearLayout.LayoutParams(wrap, wrap).apply {
                topMargin = dp(16); gravity = Gravity.CENTER_HORIZONTAL
            })
        }

        // Notes
        if (notes.isNotBlank()) {
            col.addView(TextView(this).apply {
                text = notes
                textSize = 18f
                setTextColor(Color.argb(210, 255, 255, 255))
                gravity = Gravity.CENTER
                setLineSpacing(0f, 1.25f)
            }, LinearLayout.LayoutParams(match, wrap).apply { topMargin = dp(10) })
        }

        // Spacer pushes the buttons toward the bottom
        col.addView(View(this), LinearLayout.LayoutParams(0, dp(28)))

        // OK button — big and bold
        col.addView(TextView(this).apply {
            text = theme.okLabel
            textSize = 23f
            setTextColor(0xFF1A1726.toInt())
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            background = GradientDrawable(
                GradientDrawable.Orientation.LEFT_RIGHT,
                intArrayOf(theme.accentA, theme.accentB),
            ).apply { cornerRadius = dp(22).toFloat() }
            setOnClickListener {
                try { AlarmStore.acknowledge(this@AlarmActivity, notificationId, AlarmStore.ACK_OK) } catch (_: Exception) {}
                cancelNotification(notificationId)
                AlarmSoundService.stop(this@AlarmActivity)
                finish()
            }
        }, LinearLayout.LayoutParams(match, dp(76)).apply { topMargin = dp(8) })

        // Snooze button
        col.addView(TextView(this).apply {
            text = "⏰   Remind me in 5 minutes"
            textSize = 20f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                setColor(Color.argb(40, 255, 255, 255))
                cornerRadius = dp(20).toFloat()
                setStroke(dp(2), Color.argb(110, 255, 255, 255))
            }
            setOnClickListener {
                snooze(notificationId, title, notes, soundUrl, imageUrl)
            }
        }, LinearLayout.LayoutParams(match, dp(64)).apply { topMargin = dp(14) })

        scroll.addView(col, ViewGroup.LayoutParams(match, wrap))
        root.addView(scroll, FrameLayout.LayoutParams(match, match))
        return root
    }

    // ── Minimal fallback (only used if the themed layout throws) ───────────
    private fun buildFallbackView(title: String, notificationId: Int): ViewGroup {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(0xFF2D1B69.toInt())
            setPadding(dp(32), dp(32), dp(32), dp(32))
        }
        root.addView(TextView(this).apply {
            text = "⏰ $title"
            textSize = 20f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        })
        root.addView(android.widget.Button(this).apply {
            text = "OK"
            setOnClickListener {
                try { AlarmStore.acknowledge(this@AlarmActivity, notificationId, AlarmStore.ACK_OK) } catch (_: Exception) {}
                cancelNotification(notificationId)
                AlarmSoundService.stop(this@AlarmActivity)
                finish()
            }
        }, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT,
        ).apply { topMargin = dp(20) })
        return root
    }

    private fun snooze(notificationId: Int, title: String, notes: String, soundUrl: String, imageUrl: String) {
        try { AlarmStore.acknowledge(this, notificationId, AlarmStore.ACK_SNOOZED) } catch (_: Exception) {}
        cancelNotification(notificationId)
        AlarmSoundService.stop(this)
        // Distinct id from the real scheduled alarm, and from any other
        // snooze — reuses the same one-shot ('once') scheduling path
        // AlarmReceiver already supports, so it fires exactly once and
        // does not interfere with the alarm's normal recurring schedule.
        val snoozeId = ((notificationId.toLong() + 600_000L) % Int.MAX_VALUE).toInt()
        val triggerAt = System.currentTimeMillis() + 5 * 60 * 1000L
        AlarmReceiver.schedule(this, snoozeId, triggerAt, title, "once", notes, soundUrl, imageUrl)
        finish()
    }

    private fun cancelNotification(notificationId: Int) {
        if (notificationId == 0) return
        try {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(notificationId)
        } catch (_: Exception) {
        }
    }

    private fun loadImage(imageUrl: String, target: ImageView) {
        if (imageUrl.isBlank()) return
        thread {
            val bmp = try {
                when {
                    imageUrl.startsWith("http://") || imageUrl.startsWith("https://") ->
                        URL(imageUrl).openStream().use { android.graphics.BitmapFactory.decodeStream(it) }
                    imageUrl.startsWith("file://") ->
                        android.graphics.BitmapFactory.decodeFile(imageUrl.removePrefix("file://"))
                    File(imageUrl).exists() ->
                        android.graphics.BitmapFactory.decodeFile(imageUrl)
                    else -> null
                }
            } catch (_: Exception) {
                null
            }
            if (bmp != null) runOnUiThread { target.setImageBitmap(bmp) }
        }
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    companion object {
        const val EXTRA_TITLE = "title"
        const val EXTRA_NOTES = "notes"
        const val EXTRA_SOUND_URL = "soundUrl"
        const val EXTRA_IMAGE_URL = "imageUrl"
        const val EXTRA_PLAY_SOUND = "playSound"
        const val EXTRA_NOTIFICATION_ID = "notificationId"
    }
}
