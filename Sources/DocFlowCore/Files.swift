import CryptoKit
import Darwin
import Foundation

func systemError(_ action: String, _ code: Int32 = errno) -> Problem {
    Problem("\(action). \(String(cString: strerror(code))).")
}

enum DownloadMarker {
    static let extensions = ["part", "crdownload", "download"]

    // A browser can create a sibling without changing the document's identity or contents.
    static func check(_ path: String, in directory: Int32 = AT_FDCWD, destination: Bool = false) throws {
        var info = stat()
        for ext in extensions {
            let marker = path + "." + ext
            if fstatat(directory, marker, &info, AT_SYMLINK_NOFOLLOW) == 0 {
                if destination {
                    throw Problem("A download is using this name. Wait or choose another name.", nameConflict: true)
                }
                throw Problem("This file may still be downloading. Wait for it to finish and review it again.")
            }
            let code = errno
            if code == ENAMETOOLONG && (marker as NSString).lastPathComponent.utf8.count > NAME_MAX { continue }
            guard code == ENOENT else { throw Problem("Could not check for unfinished downloads. Check folder access.") }
        }
    }
}

// Refuse implicit downloads on this thread even if a file is evicted between stat and open.
package func localOnly<T>(_ work: () throws -> T) throws -> T {
    let type = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES
    let old = getiopolicy_np(type, IOPOL_SCOPE_THREAD)
    guard old >= 0, setiopolicy_np(type, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_OFF) == 0
    else { throw Problem("Could not prevent an automatic download.") }
    defer { setiopolicy_np(type, IOPOL_SCOPE_THREAD, old) }
    return try work()
}

package struct FileID: Codable, Hashable, Sendable {
    let device: Int32
    let inode: UInt64
    let created: Int
    let nanos: Int

    init(_ s: stat) {
        device = s.st_dev
        inode = s.st_ino
        created = s.st_birthtimespec.tv_sec
        nanos = s.st_birthtimespec.tv_nsec
    }
}

package struct FileStamp: Codable, Hashable, Sendable {
    package let id: FileID
    package let size: Int64
    let modified: Int
    let nanos: Int
    package let cloudOnly: Bool

    init(_ s: stat) throws {
        guard (s.st_mode & S_IFMT) == S_IFREG else { throw Problem("Only regular files are supported.") }
        id = FileID(s)
        size = s.st_size
        modified = s.st_mtimespec.tv_sec
        nanos = s.st_mtimespec.tv_nsec
        cloudOnly = (s.st_flags & UInt32(SF_DATALESS)) != 0
    }

    package static func inspect(_ url: URL) throws -> Self {
        var s = stat()
        guard lstat(url.path, &s) == 0 else { throw systemError("Cannot inspect \(url.lastPathComponent)") }
        return try Self(s)
    }
}

package struct FileVersion: Codable, Hashable, Sendable {
    package let url: URL
    package let stamp: FileStamp
    package let hash: String

    private static let contentLimit: Int64 = 100 * 1024 * 1024

    package static func read(_ url: URL, expected: FileStamp? = nil) throws -> Self {
        try load(url, expected: expected, retainingContents: false).version
    }

    // Intake can extract text from the same bytes it hashes. Verification and large files stream only.
    static func load(_ url: URL, expected: FileStamp?, retainingContents: Bool) throws -> (version: Self, contents: Data?) {
        try localOnly {
            let before = try FileStamp.inspect(url)
            if let expected, expected != before { throw Problem("The document changed. Review the new version.") }
            guard !before.cloudOnly else { throw Problem("Download this file before reading it.") }
            let fd = open(url.path, O_RDONLY | O_NOFOLLOW_ANY | O_CLOEXEC | O_NONBLOCK)
            guard fd >= 0 else { throw systemError("Cannot read \(url.lastPathComponent)") }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            defer { try? handle.close() }
            var info = stat()
            guard fstat(fd, &info) == 0, try FileStamp(info) == before else { throw Problem("The file changed before it opened.") }
            var hash = SHA256()
            let capture = retainingContents && before.size <= contentLimit
            var bytes = Data()
            if capture { bytes.reserveCapacity(Int(before.size)) }
            var size: Int64 = 0
            while let part = try handle.read(upToCount: 1024 * 1024), !part.isEmpty {
                size += Int64(part.count)
                guard size <= before.size else { throw Problem("The file changed while being read.") }
                hash.update(data: part)
                if capture { bytes.append(part) }
            }
            guard size == before.size, fstat(fd, &info) == 0, try FileStamp(info) == before,
                  try FileStamp.inspect(url) == before else { throw Problem("The file changed while being read.") }
            let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
            return (FileVersion(url: url, stamp: before, hash: digest), capture ? bytes : nil)
        }
    }
}

package enum Location: String, Codable, Sendable {
    case local, iCloud, shared, unknown

    package static func detect(_ url: URL) -> Self {
        // A missing ubiquitous-item key is normal for plain local files.
        let url = URL(fileURLWithPath: url.path, isDirectory: url.hasDirectoryPath)
        guard let v = try? url.resourceValues(forKeys: [.volumeIsLocalKey, .isUbiquitousItemKey, .ubiquitousItemIsSharedKey]) else { return .unknown }
        if v.ubiquitousItemIsShared == true { return .shared }
        if v.isUbiquitousItem == true || url.path.contains("/Library/Mobile Documents/") {
            return v.ubiquitousItemIsShared == false ? .iCloud : .unknown
        }
        let path = url.path + "/"
        if path.hasPrefix("/Users/Shared/") || path.contains("/Public/") { return .shared }
        guard v.volumeIsLocal == true, !FileManager.default.isUbiquitousItem(at: url),
              !providerManaged(url) else { return .unknown }
        return .local
    }

    static func providerManaged(_ url: URL) -> Bool {
        let path = url.path.lowercased() + "/"
        if ["/library/cloudstorage/", "/library/mobile documents/", "/dropbox/", "/onedrive/", "/google drive/"]
            .contains(where: { path.contains($0) }) { return true }
        let count = listxattr(url.path, nil, 0, XATTR_NOFOLLOW)
        guard count >= 0 && count < 65_536 else { return true }
        if count == 0 { return false }
        var names = [CChar](repeating: 0, count: count)
        guard listxattr(url.path, &names, count, XATTR_NOFOLLOW) == count else { return true }
        return names.split(separator: 0).contains { name in
            String(decoding: name.map { UInt8(bitPattern: $0) }, as: UTF8.self).lowercased().contains("fileprovider")
        }
    }
}

// Only resolve aliases on the folder the user selected. Descendants must be link-free.
package func canonicalFolder(_ url: URL) throws -> URL {
    guard let path = realpath(url.path, nil) else { throw systemError("Cannot locate folder") }
    defer { free(path) }
    return URL(fileURLWithPath: String(cString: path), isDirectory: true)
}

extension FileVersion {
    package func contents() throws -> Data {
        guard stamp.size <= Self.contentLimit else { throw Problem("Over the 100 MB preview and extraction limit.") }
        try DownloadMarker.check(url.path)
        let loaded = try Self.load(url, expected: stamp, retainingContents: true)
        guard loaded.version == self, let data = loaded.contents else {
            throw Problem("The document changed. Review the new version.")
        }
        return data
    }
}
