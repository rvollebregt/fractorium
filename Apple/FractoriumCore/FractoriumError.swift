import Foundation

public enum FractoriumError: Error, Equatable {
    case engineStartFailed(String)
    case loadFailed(String)
    case saveFailed(String)
    case rendererUnavailable(String)
    case renderFailed(String)
    case imageEncodingFailed(String)
    case cancelled
}
