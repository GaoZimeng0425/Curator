package dev.curator.reader.data

import dev.local.remotelink.client.DialException
import dev.local.remotelink.client.Dialer
import dev.local.remotelink.core.LinkRejectedException
import dev.local.remotelink.core.LinkRejection
import java.io.IOException
import kotlin.coroutines.cancellation.CancellationException
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.SerializationException
import retrofit2.HttpException

/** 仓库层从这里拿 API。Mac 换了地址、手机换了网，由它换到连得上的那个，上面不用管 */
interface ApiRoute {
    /** 现在能用的；每个地址都连不上时抛 IOException */
    suspend fun api(): ReadApi

    /** 用 [api] 没连上，下一次取数前重新找 */
    fun lost(api: ReadApi) = Unit

    /** 手机换了网，下一次取数前重新找 */
    fun recheck() = Unit
}

/**
 * 一份配对的几个地址里，用现在连得上的那个。只有一个地址时（换成 remote-link 之前配对的）直接用，不多试。
 * 只在取数之前换地址，不重发已经发出去的请求：收录、移动重发会做两遍。
 */
class PairedRoute(
    saved: ConnectionPayload,
    private val dialer: Dialer = Dialer(4.seconds),
    /** 换了地址时叫一次。调的人先看还是不是同一份配对再存：这时用户可能刚扫了新码 */
    private val onMoved: suspend (ConnectionPayload) -> Unit = {},
) : ApiRoute {
    private class Stop(val payload: ConnectionPayload) {
        val api = ApiFactory.create(payload)
    }

    private val turn = Mutex()

    @Volatile private var here = Stop(saved)

    @Volatile private var needsDial = saved.others.isNotEmpty()

    @Volatile private var failedRounds = 0
    private var lastFailure: IOException? = null

    val payload: ConnectionPayload get() = here.payload

    override suspend fun api(): ReadApi {
        val seen = failedRounds
        return turn.withLock {
            // 几个请求一起等着时只试一轮，试不通就一起报，不一个接一个地再等
            if (failedRounds != seen) lastFailure?.let { throw it }
            if (needsDial) dial()
            here.api
        }
    }

    override fun lost(api: ReadApi) {
        if (api === here.api) recheck()
    }

    override fun recheck() {
        needsDial = here.payload.others.isNotEmpty()
    }

    private suspend fun dial() {
        val from = here.payload
        // 先清掉再试：试的时候又换了网，recheck 会重新置上
        needsDial = false
        val reached = try {
            dialer.firstReachable(from.endpoints) { probe(from.movedTo(it)) }.endpoint
        } catch (error: DialException.Unauthorized) {
            // 就用这个地址，后面的请求自己会拿到 401，报「重新扫码」
            error.endpoint
        } catch (error: DialException.Unreachable) {
            needsDial = true
            lastFailure = IOException(error.message, error)
            failedRounds += 1
            throw checkNotNull(lastFailure)
        } catch (error: CancellationException) {
            needsDial = true
            throw error
        }
        if (reached == from.endpoints.first()) return
        here = Stop(from.movedTo(reached))
        onMoved(here.payload)
    }

    /**
     * 换一个网，同一个私网地址可能是别人的设备：先不带 token 问一声，回的是 Curator 的 401 才把 token 给它。
     * 认出来以后有应答就算连得上：服务出错、数据格式不认识，由后面真正的请求去报。
     */
    private suspend fun probe(payload: ConnectionPayload) {
        val greeting = refusal(payload.copy(token = ""))
        if (greeting?.code() != 401 || greeting.response()?.errorBody()?.string() != CURATOR_REFUSAL) {
            throw IOException("${payload.host} 上的不是 Curator")
        }
        when (refusal(payload)?.code()) {
            401 -> throw LinkRejectedException(LinkRejection.Unauthorized)
            403 -> throw LinkRejectedException(LinkRejection.ForbiddenSource)
        }
    }

    private suspend fun refusal(payload: ConnectionPayload): HttpException? = try {
        ApiFactory.create(payload).tree()
        null
    } catch (error: HttpException) {
        error
    } catch (_: SerializationException) {
        null
    }

    private companion object {
        /** Mac 端 RemoteReadResponses.unauthorizedBody */
        const val CURATOR_REFUSAL = """{"error":"unauthorized"}"""
    }
}
