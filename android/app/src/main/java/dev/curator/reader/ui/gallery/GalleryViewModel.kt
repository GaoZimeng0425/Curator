package dev.curator.reader.ui.gallery

import androidx.compose.runtime.staticCompositionLocalOf
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.curator.reader.ui.detail.BodyStore

/** 详情看图要跨旋转留着的东西；连着一个资料库时只有一份，挂在 LibrarySession 上 */
class GalleryViewModel : ViewModel() {
    val ledger = ImageLedger()
    val viewer = ImageViewerState(ledger)
    val bodies = BodyStore(viewModelScope)
}

/** 由 ReaderApp 给出 */
val LocalGallery = staticCompositionLocalOf<GalleryViewModel> { error("LocalGallery 要在 ReaderApp 里用") }
