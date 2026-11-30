package com.example.reading_sanctuary_app

import android.content.ContentResolver
import android.net.Uri
import android.os.CancellationSignal
import android.os.OperationCanceledException
import android.provider.DocumentsContract
import java.util.ArrayDeque
import java.util.Locale

internal object SafBookFiles {
    val extensions = setOf("pdf", "epub", "docx", "txt", "mp3", "m4b", "m4a")

    fun list(
        contentResolver: ContentResolver,
        treeUri: Uri,
        extensions: Set<String>,
        signal: CancellationSignal? = null,
        includeHidden: Boolean = false
    ): List<Map<String, Any>> {
        val treeUriStr = treeUri.toString()
        val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)

        val fileList = mutableListOf<Map<String, Any>>()
        val folderQueue = ArrayDeque<String>()
        folderQueue.add(rootDocId)

        val visitedDocIds = HashSet<String>()
        val maxDepth = 20
        var currentDepth = 0

        while (folderQueue.isNotEmpty() && currentDepth < maxDepth) {
            val batchSize = folderQueue.size
            for (i in 0 until batchSize) {
                signal?.throwIfCanceled()
                val currentDocId = folderQueue.poll() ?: continue
                if (!visitedDocIds.add(currentDocId)) continue

                val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, currentDocId)

                try {
                    contentResolver.query(
                        childrenUri,
                        arrayOf(
                            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                            DocumentsContract.Document.COLUMN_MIME_TYPE,
                            DocumentsContract.Document.COLUMN_SIZE,
                            DocumentsContract.Document.COLUMN_LAST_MODIFIED
                        ),
                        null,
                        null,
                        null, signal
                    )?.use { cursor ->
                        val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                        val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                        val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                        val sizeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
                        val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)

                        while (cursor.moveToNext()) {
                            val childDocId = (if (idIdx >= 0) cursor.getString(idIdx) else null) ?: continue
                            val displayName = (if (nameIdx >= 0) cursor.getString(nameIdx) else null) ?: ""
                            val mimeType = (if (mimeIdx >= 0) cursor.getString(mimeIdx) else null) ?: ""
                            val size = if (sizeIdx >= 0) cursor.getLong(sizeIdx) else 0L
                            val lastModified = if (modIdx >= 0) cursor.getLong(modIdx) else 0L

                            if (mimeType == DocumentsContract.Document.MIME_TYPE_DIR) {
                                // Skip hidden directories (starting with '.') unless includeHidden is enabled
                                if (includeHidden || !displayName.startsWith(".")) {
                                    folderQueue.add(childDocId)
                                }
                            } else {
                                if (!includeHidden && displayName.startsWith(".")) {
                                    continue
                                }
                                // Check supported extension
                                val ext = displayName.substringAfterLast('.', "").lowercase(Locale.ROOT)
                                if (ext.isNotEmpty() && extensions.contains(ext)) {
                                    val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, childDocId)
                                    fileList.add(
                                        mapOf(
                                            "uri" to docUri.toString(),
                                            "name" to displayName,
                                            "size" to size,
                                            "lastModified" to lastModified,
                                            "mimeType" to mimeType,
                                            "extension" to ext,
                                            "parentFolderUri" to treeUriStr
                                        )
                                    )
                                }
                            }
                        }
                    }
                } catch (e: OperationCanceledException) {
                    throw e
                } catch (e: SecurityException) {
                    if (currentDocId == rootDocId) throw e
                    // Subfolder inaccessible - skip individually without aborting
                } catch (e: Exception) {
                    if (currentDocId == rootDocId) throw e
                    // Inaccessible directory - skip individually
                }
            }
            currentDepth++
        }

        return fileList
    }
}
