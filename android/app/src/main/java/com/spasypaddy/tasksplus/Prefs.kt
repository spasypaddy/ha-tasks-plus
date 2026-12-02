package com.spasypaddy.tasksplus

import android.content.Context

/** Connection details and the last list we fetched, kept in this app's private storage. */
object Prefs {
    private fun sp(c: Context) = c.applicationContext.getSharedPreferences("tasksplus", Context.MODE_PRIVATE)

    fun url(c: Context): String? = sp(c).getString("url", null)
    fun token(c: Context): String? = sp(c).getString("token", null)
    fun cache(c: Context): String? = sp(c).getString("cache", null)
    fun lastSync(c: Context): Long = sp(c).getLong("synced", 0L)

    /** The Home Assistant page the widget opens, e.g. /tasks-plus or /dashboard-home/tasks */
    fun openPath(c: Context): String = sp(c).getString("open_path", null) ?: DEFAULT_OPEN_PATH

    fun saveOpenPath(c: Context, path: String) {
        sp(c).edit().putString("open_path", path).apply()
    }

    const val DEFAULT_OPEN_PATH = "/tasks-plus"

    /**
     * Accepts a page path or a whole copied address and keeps just the page part:
     * "https://x.ui.nabu.casa/dashboard-home/tasks?edit=1" -> "/dashboard-home/tasks"
     */
    fun cleanPath(input: String): String {
        var s = input.trim()
        if (s.isEmpty()) return DEFAULT_OPEN_PATH
        val scheme = s.indexOf("://")
        if (scheme >= 0) {
            val slash = s.indexOf('/', scheme + 3)
            s = if (slash >= 0) s.substring(slash) else "/"
        }
        s = s.substringBefore('?').substringBefore('#').trimEnd('/')
        if (!s.startsWith("/")) s = "/$s"
        return if (s == "/") DEFAULT_OPEN_PATH else s
    }

    fun saveConnection(c: Context, url: String, token: String) {
        sp(c).edit().putString("url", url).putString("token", token).apply()
    }

    fun saveCache(c: Context, json: String, synced: Boolean) {
        val e = sp(c).edit().putString("cache", json)
        if (synced) e.putLong("synced", System.currentTimeMillis())
        e.apply()
    }
}
