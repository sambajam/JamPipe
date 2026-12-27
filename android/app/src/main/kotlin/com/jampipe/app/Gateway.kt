package com.jampipe.app

import org.schabi.newpipe.extractor.Image
import org.schabi.newpipe.extractor.InfoItem
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.Page
import org.schabi.newpipe.extractor.StreamingService
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.ExtractionException
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.kiosk.KioskInfo
import org.schabi.newpipe.extractor.linkhandler.SearchQueryHandler
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.search.SearchInfo
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import org.schabi.newpipe.extractor.stream.VideoStream
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody

/**
 * Fala com o YouTube usando o NewPipe Extractor v0.27.2.
 *
 * Tudo roda no aparelho. Não há servidor do JamPipe, conta, anúncio ou analytics.
 * Esta classe não usa APIs do Android, então também roda em testes JVM locais.
 */
object NewPipeGateway {
    private const val USER_AGENT =
        "Mozilla/5.0 (Windows NT 10.0; rv:91.0) Gecko/20100101 Firefox/91.0"

    private const val SEARCH_URL =
        "https://www.youtube.com/youtubei/v1/search?prettyPrint=false"

    private var cachedYoutube: StreamingService? = null
    private var cachedLocale: String? = null

    /**
     * Serviço do YouTube com o idioma e a região pedidos.
     *
     * O NewPipe Extractor guarda o idioma/região na inicialização, então o
     * serviço é recriado quando a combinação muda (por exemplo, ao trocar de
     * filtro nas configurações).
     */
    @Synchronized
    private fun youtubeFor(language: String?, region: String?): StreamingService {
        val hl = language?.trim()?.ifEmpty { null } ?: "pt"
        val gl = region?.trim()?.ifEmpty { null } ?: "BR"
        val key = "$hl-$gl"
        val current = cachedYoutube
        if (current != null && cachedLocale == key) return current
        NewPipe.init(ExtractorDownloader(), Localization(hl, gl))
        val service = NewPipe.getService("YouTube")
        cachedYoutube = service
        cachedLocale = key
        return service
    }

    /** Vídeos de uma seção do YouTube (ao vivo ou podcasts). */
    @Throws(IOException::class, ExtractionException::class)
    fun home(kioskId: String): Map<String, Any?> {
        val kiosk = kioskId.ifBlank { "live" }
        val extractor = youtubeFor("pt", "BR").kioskList.getExtractorById(kiosk, null)
        extractor.fetchPage()
        val info = KioskInfo.getInfo(extractor)
        return linkedMapOf(
            "section" to info.name,
            "items" to info.relatedItems.mapNotNull(::toStreamItem),
        )
    }

    /**
     * Busca somente vídeos, sem canais, playlists ou anúncios.
     *
     * [page] é o `nextPage` da página anterior; quando vem preenchido, devolve
     * a próxima página da mesma busca. O resultado traz `nextPage` para
     * continuar (ou nulo quando não há mais conteúdo).
     */
    @Throws(IOException::class, ExtractionException::class)
    fun search(
        rawQuery: String,
        page: String? = null,
        language: String? = null,
        region: String? = null,
    ): Map<String, Any?> {
        val query = rawQuery.trim()
        if (query.isEmpty()) {
            return linkedMapOf(
                "query" to "",
                "items" to emptyList<Map<String, Any?>>(),
                "nextPage" to null,
            )
        }
        val service = youtubeFor(language, region)
        val handler: SearchQueryHandler =
            service.searchQHFactory.fromQuery(query, listOf("videos"), "")
        val token = page?.trim().orEmpty()
        return if (token.isEmpty()) {
            val info = SearchInfo.getInfo(service, handler)
            linkedMapOf(
                "query" to info.searchString,
                "items" to info.relatedItems.mapNotNull(::toStreamItem),
                "nextPage" to info.nextPage?.id,
            )
        } else {
            val more = SearchInfo.getMoreItems(service, handler, Page(SEARCH_URL, token))
            linkedMapOf(
                "query" to query,
                "items" to more.items.mapNotNull(::toStreamItem),
                "nextPage" to more.nextPage?.id,
            )
        }
    }

    /** Extrai título, canal, descrição, qualidades e vídeos relacionados. */
    @Throws(IOException::class, ExtractionException::class)
    fun extract(url: String): Map<String, Any?> {
        require(url.isNotBlank()) { "Link do vídeo vazio." }
        val info = StreamInfo.getInfo(youtubeFor("pt", "BR"), url)

        // getVideoStreams() traz vídeos com áudio. Preferimos MP4/WebM progressivos,
        // que tocam direto no player sem precisar juntar faixas.
        val streams = info.videoStreams
            .asSequence()
            .filter { it.content.isNotBlank() }
            .filter {
                it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP ||
                    it.deliveryMethod == DeliveryMethod.HLS
            }
            .sortedWith(
                compareByDescending<VideoStream> { it.height }
                    .thenByDescending { it.bitrate },
            )
            .distinctBy { it.height to (it.format?.name ?: "UNKNOWN") }
            .map(::toStreamOption)
            .toMutableList()

        // Alguns vídeos (principalmente ao vivo) só oferecem a playlist HLS.
        if (streams.isEmpty() && !info.hlsUrl.isNullOrBlank()) {
            streams += linkedMapOf(
                "url" to info.hlsUrl,
                "quality" to "Automático",
                "format" to "HLS",
                "height" to 0,
                "fps" to 0,
                "bitrate" to 0,
                "delivery" to DeliveryMethod.HLS.name,
            )
        }

        return linkedMapOf(
            "url" to info.url,
            "title" to info.name,
            "uploader" to (info.uploaderName ?: ""),
            "views" to info.viewCount,
            "duration" to info.duration,
            "uploadDate" to (info.textualUploadDate ?: ""),
            "description" to (info.description?.content() ?: ""),
            "thumbnail" to bestThumbnail(info.thumbnails),
            "streams" to streams,
            "related" to info.relatedItems.mapNotNull(::toStreamItem),
        )
    }

    private fun toStreamOption(stream: VideoStream): Map<String, Any?> = linkedMapOf(
        "url" to stream.content,
        "quality" to stream.resolution.orEmpty(),
        "format" to (stream.format?.name ?: "UNKNOWN"),
        "height" to stream.height,
        "fps" to stream.fps,
        "bitrate" to stream.bitrate,
        "delivery" to stream.deliveryMethod.name,
    )

    private fun toStreamItem(item: InfoItem): Map<String, Any?>? {
        val stream = item as? StreamInfoItem ?: return null
        return linkedMapOf(
            "url" to stream.url,
            "title" to stream.name,
            "uploader" to (stream.uploaderName ?: ""),
            "duration" to stream.duration,
            "views" to stream.viewCount,
            "thumbnail" to bestThumbnail(stream.thumbnails),
            "uploadDate" to (stream.textualUploadDate ?: ""),
        )
    }

    /** Escolhe uma miniatura próxima de 640 px de largura, sem perder a proporção. */
    private fun bestThumbnail(images: List<Image>): String? {
        if (images.isEmpty()) return null
        val landscape = images.filter {
            it.width > 0 && (it.height <= 0 || it.width >= it.height)
        }
        val pool = landscape.ifEmpty { images }
        return pool.minByOrNull { image ->
            if (image.width > 0) abs(image.width - 640) else Int.MAX_VALUE
        }?.url ?: images.first().url
    }

    /** Implementação mínima do Downloader do NewPipe Extractor usando OkHttp. */
    private class ExtractorDownloader : Downloader() {
        private val client: OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(20, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build()

        override fun execute(request: Request): Response {
            val body = request.dataToSend()?.toRequestBody(null)
            val builder = okhttp3.Request.Builder()
                .url(request.url())
                .method(request.httpMethod(), body)
                .header("User-Agent", USER_AGENT)

            request.headers().forEach { (name, values) ->
                builder.removeHeader(name)
                values.forEach { value -> builder.addHeader(name, value) }
            }

            client.newCall(builder.build()).execute().use { response ->
                if (response.code == 429) {
                    throw ReCaptchaException(
                        "O YouTube pediu uma verificação (limite de solicitações).",
                        request.url(),
                    )
                }
                return Response(
                    response.code,
                    response.message,
                    response.headers.toMultimap(),
                    response.body?.string(),
                    response.request.url.toString(),
                )
            }
        }
    }
}
