package com.thebase.app

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Receives the invitation links to the bar and hands them to the app that is already open.
 * Without it, some apps (WhatsApp) would open a second copy of The Base inside their own window.
 */
class InviteActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_VIEW)
                .setData(intent.data)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        )
        finish()
    }
}
