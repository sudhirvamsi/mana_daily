package com.manadaily.app

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.widget.Toast

/** Takes one shared message, then opens the app, where the user decides about it. */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val text = if (intent?.action == Intent.ACTION_SEND) intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() else null
        if (text != null && BankInbox.add(this, text, "", System.currentTimeMillis(), "shared")) {
            packageManager.getLaunchIntentForPackage(packageName)?.let(::startActivity)
        } else {
            Toast.makeText(this, R.string.share_nothing, Toast.LENGTH_LONG).show()
        }
        finish()
    }
}
