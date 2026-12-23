package com.example.flutter_sample_apps.fido

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import com.linecorp.webauthn.db.CredentialSourceStorage
import com.linecorp.webauthn.model.PublicKeyCredentialSource
import com.linecorp.webauthn.model.PublicKeyCredentialType
import java.util.UUID

@Database(
    entities = [PubKeyCredSourceEntity::class],
    version = 1,
    exportSchema = false,
)
internal abstract class RoomCredentialSourceStorage :
    RoomDatabase(),
    CredentialSourceStorage {
    companion object {
        @Volatile
        private var instance: RoomCredentialSourceStorage? = null

        fun build(context: Context): RoomCredentialSourceStorage {
            return instance ?: synchronized(this) {
                instance ?: Room
                    .databaseBuilder(
                        context.applicationContext,
                        RoomCredentialSourceStorage::class.java,
                        "fido2_database",
                    ).build()
                    .also { instance = it }
            }
        }
    }

    abstract fun credDao(): RoomCredDao

    override fun store(credSource: PublicKeyCredentialSource) {
        credDao().insertCredentialSource(
            PubKeyCredSourceEntity(
                credType = credSource.type,
                credId = credSource.id,
                rpId = credSource.rpId,
                userHandle = credSource.userHandle,
                aaguid = credSource.aaguid,
                signatureCounter = 0L,
            ),
        )
    }

    override fun loadAll(aaguid: UUID?): List<PublicKeyCredentialSource> {
        return credDao().selectCredentialSources()
            .filter { aaguid == null || it.aaguid == aaguid }
            .map {
                PublicKeyCredentialSource(
                    type = it.credType,
                    id = it.credId,
                    rpId = it.rpId,
                    userHandle = it.userHandle,
                    aaguid = it.aaguid,
                )
            }
    }

    override fun load(credId: String): PublicKeyCredentialSource? {
        val entity = credDao().selectCredentialSource(credId) ?: return null
        return PublicKeyCredentialSource(
            type = entity.credType,
            id = entity.credId,
            rpId = entity.rpId,
            userHandle = entity.userHandle,
            aaguid = entity.aaguid,
        )
    }

    override fun delete(credId: String) {
        credDao().deleteCredentialSource(credId)
    }

    override fun increaseSignatureCounter(credId: String) {
        credDao().increaseSignatureCounter(credId)
    }

    override fun getSignatureCounter(credId: String): UInt =
        credDao().selectSignatureCounter(credId).toUInt()
}

@Dao
internal interface RoomCredDao {
    @Insert(onConflict = OnConflictStrategy.ABORT)
    fun insertCredentialSource(credSource: PubKeyCredSourceEntity)

    @Query("SELECT * FROM cred_source_table WHERE credId = :credId")
    fun selectCredentialSource(credId: String): PubKeyCredSourceEntity?

    @Query("SELECT * FROM cred_source_table")
    fun selectCredentialSources(): List<PubKeyCredSourceEntity>

    @Query("DELETE FROM cred_source_table WHERE credId = :credId")
    fun deleteCredentialSource(credId: String)

    @Query("DELETE FROM cred_source_table")
    fun deleteCredentialSources()

    @Query("UPDATE cred_source_table SET signatureCounter = signatureCounter + 1 WHERE credId = :credId")
    fun increaseSignatureCounter(credId: String)

    @Query("SELECT signatureCounter FROM cred_source_table WHERE credId = :credId")
    fun selectSignatureCounter(credId: String): Long
}

@Entity(tableName = "cred_source_table")
internal data class PubKeyCredSourceEntity(
    val credType: String = PublicKeyCredentialType.PUBLIC_KEY.value,
    @PrimaryKey
    val credId: String,
    val rpId: String,
    val userHandle: String?,
    val aaguid: UUID,
    val signatureCounter: Long,
)