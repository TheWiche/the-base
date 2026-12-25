package com.thebase.app

import androidx.core.content.FileProvider

/** Its own class, so it never clashes with the FileProvider of a plugin. */
class UpdateFileProvider : FileProvider()
