package com.ruhulaminrevens.netcare_pro

import android.app.Activity
import androidx.core.content.ContextCompat
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential

/**
 * "Sign in with Google" through Android's Credential Manager. It returns a
 * Google ID token that the Flutter side exchanges for a Firebase session.
 */
class GoogleAccount(private val activity: Activity) {
    private val manager by lazy { CredentialManager.create(activity) }

    fun signIn(webClientId: String, done: (Map<String, Any?>) -> Unit) {
        val option = GetSignInWithGoogleOption.Builder(webClientId).build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
        manager.getCredentialAsync(
            activity,
            request,
            null,
            ContextCompat.getMainExecutor(activity),
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(result: GetCredentialResponse) {
                    val credential = result.credential
                    if (credential is CustomCredential &&
                        credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
                    ) {
                        val google = runCatching { GoogleIdTokenCredential.createFrom(credential.data) }
                            .getOrNull()
                        if (google == null) {
                            done(mapOf("error" to "bad_credential"))
                        } else {
                            done(
                                mapOf(
                                    "idToken" to google.idToken,
                                    "email" to google.id,
                                    "name" to google.displayName,
                                    "photo" to google.profilePictureUri?.toString(),
                                ),
                            )
                        }
                    } else {
                        done(mapOf("error" to "bad_credential"))
                    }
                }

                override fun onError(e: GetCredentialException) {
                    val cancelled = e is GetCredentialCancellationException
                    done(mapOf("error" to if (cancelled) "cancelled" else "failed", "message" to e.message))
                }
            },
        )
    }

    fun signOut(done: () -> Unit) {
        manager.clearCredentialStateAsync(
            ClearCredentialStateRequest(),
            null,
            ContextCompat.getMainExecutor(activity),
            object : CredentialManagerCallback<Void?, ClearCredentialException> {
                override fun onResult(result: Void?) = done()
                override fun onError(e: ClearCredentialException) = done()
            },
        )
    }
}
