#include "noteindex.h"
#include "backend.h"
#include "markdownhighlighter.h"

#include <QDir>
#include <QFile>
#include <QUrl>

namespace {
QString stem(QString name) {
    if (name.endsWith(".md", Qt::CaseInsensitive))
        name.chop(3);
    return name;
}

int subsequence(const QString &text, const QString &query) {
    if (query.isEmpty())
        return 0;
    const int contiguous = text.indexOf(query);
    if (contiguous >= 0)
        return text == query ? 10000 : contiguous == 0 ? 8000 : 6000 - qMin(contiguous, 999);

    int score = 3000;
    int from = 0;
    for (const QChar c : query) {
        const int at = text.indexOf(c, from);
        if (at < 0)
            return -1;
        if (at == 0 || !text.at(at - 1).isLetterOrNumber())
            score += 20;
        if (at == from)
            score += 10;
        score -= qMin(at - from, 100);
        from = at + 1;
    }
    return qBound(0, score, 4999);
}
}

int IndexedNote::score(const QString &query) const {
    const int byTitle = subsequence(MarkdownHighlighter::searchFolded(title), query);
    const int byPath = subsequence(MarkdownHighlighter::searchFolded(relativePath), query);
    return qMax(byTitle >= 0 ? byTitle + 1000 : -1, byPath);
}

QVariantMap IndexedNote::row(bool pinned) const {
    QStringList links;
    for (const auto &link : metadata.links)
        links.append(link.target);
    return {{"path", path}, {"url", QUrl::fromLocalFile(path)}, {"relativePath", relativePath},
            {"folder", folder}, {"fileName", QFileInfo(path).fileName()}, {"title", title},
            {"snippet", metadata.snippet}, {"modified", modified}, {"wordCount", words},
            {"tags", metadata.tags}, {"links", links}, {"pinned", pinned}};
}

QVariantMap IndexedNote::search(const QString &query, bool pinned) const {
    if (query.isEmpty())
        return {};
    const int first = foldedText.indexOf(query);
    if (first < 0)
        return {};

    // The fold keeps the original UTF-16 offsets. Flatten newlines one-for-one
    // so highlighted ranges still address the exact text shown in the snippet.
    const int length = query.size();
    const int start = qMax(0, first - 52);
    const QString snippet = text.mid(start, qMax(180, first - start + length)).replace('\n', ' ');
    QVariantList ranges;
    int total = 0;
    for (int at = first; at >= 0; at = foldedText.indexOf(query, at + length)) {
        ++total;
        if (at + length <= start + snippet.size())
            ranges.append(QVariantMap{{"start", at - start}, {"length", length}});
    }
    auto result = row(pinned);
    result.insert("snippet", snippet);
    result.insert("matchStart", first);
    result.insert("matchLength", length);
    result.insert("matchCount", total);
    result.insert("matchRanges", ranges);
    return result;
}

bool NoteIndex::inside(const QString &root, const QString &path) {
    return !root.isEmpty() && !path.isEmpty() &&
           (root == path || path.startsWith(root == "/" ? root : root + "/"));
}

void NoteIndex::readNote(const QString &path) {
    notes.remove(path);
    const QFileInfo info(path);
    if (!info.isFile() || info.canonicalFilePath() != path ||
        info.suffix().compare("md", Qt::CaseInsensitive) != 0)
        return;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        error = QObject::tr("Could not read %1.").arg(path);
        return;
    }
    IndexedNote note;
    note.path = path;
    note.relativePath = QDir(root).relativeFilePath(path);
    note.folder = note.relativePath.section('/', 0, -2);
    note.modified = info.lastModified();
    note.size = info.size();
    note.text = QString::fromUtf8(file.readAll());
    if (file.error() != QFileDevice::NoError) {
        error = QObject::tr("Could not read %1.").arg(path);
        return;
    }
    note.foldedText = MarkdownHighlighter::searchFolded(note.text);
    note.metadata = MarkdownMetadata::parse(note.text);
    note.title = note.metadata.outline.value(0).toMap().value("title").toString();
    if (note.title.isEmpty())
        note.title = info.completeBaseName();
    note.words = Backend::countWords(note.text);
    notes.insert(path, note);
}

void NoteIndex::update(const QSet<QString> &files, const QSet<QString> &directories) {
    error.clear();
    if (root.isEmpty())
        return;
    QSet<QString> pending = directories;
    if (files.isEmpty() && directories.isEmpty()) {
        notes.clear();
        folders.clear();
        pending.insert(root);
    }
    for (const QString &file : files)
        readNote(file);

    // Directory events report only the parent. Compare its immediate children,
    // descending into new folders only. Direct file events always re-read, even
    // for same-size edits inside a filesystem timestamp tick.
    while (!pending.isEmpty()) {
        const QString path = *pending.cbegin();
        pending.remove(path);
        const QFileInfo directory(path);
        if (!directory.isDir() || directory.canonicalFilePath() != path) {
            folders.removeIf([&](const QString &folder) { return inside(path, folder); });
            notes.removeIf([&](auto it) { return inside(path, it.key()); });
            if (path == root)
                error = QObject::tr("The notes folder is unavailable.");
            continue;
        }
        folders.insert(path);
        QSet<QString> children;
        const auto entries = QDir(path).entryInfoList(
            QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks, QDir::NoSort);
        for (const auto &info : entries) {
            const QString child = info.absoluteFilePath();
            children.insert(child);
            if (info.isDir()) {
                if (!folders.contains(child))
                    pending.insert(child);
            } else if (info.suffix().compare("md", Qt::CaseInsensitive) == 0) {
                const auto previous = notes.constFind(child);
                if (previous == notes.cend() || previous->modified != info.lastModified() ||
                    previous->size != info.size())
                    readNote(child);
            }
        }
        if (directories.isEmpty())
            continue;
        for (const QString &folder : std::as_const(folders))
            if (folder != root && QFileInfo(folder).absolutePath() == path && !children.contains(folder))
                pending.insert(folder);
        notes.removeIf([&](auto it) {
            return QFileInfo(it.key()).absolutePath() == path && !children.contains(it.key());
        });
    }

    aliases.clear();
    for (const auto &note : std::as_const(notes))
        aliases.insert(note.title.toCaseFolded(), note.path);
    for (const auto &note : std::as_const(notes))
        aliases.insert(QFileInfo(note.path).completeBaseName().toCaseFolded(), note.path);
    for (const auto &note : std::as_const(notes))
        aliases.insert(stem(note.relativePath).toCaseFolded(), note.path);
}

QString NoteIndex::resolve(QString target, const QString &source, bool wiki) const {
    if (target.startsWith("[[") && target.endsWith("]]"))
        target = target.mid(2, target.size() - 4);
    target = target.section('#', 0, 0).section('|', 0, 0).trimmed();
    if (!wiki) {
        const QUrl url(target);
        if (!url.isRelative() && !url.isLocalFile())
            return {};
        target = url.isLocalFile() ? url.toLocalFile() : url.path();
    }
    if (target.isEmpty())
        return {};
    if (target.startsWith('/') && !inside(root, target))
        target = QDir(root).filePath(target.mid(1));
    const QDir base(source.isEmpty() ? root : QFileInfo(source).absolutePath());
    const QString path = QDir::cleanPath(base.absoluteFilePath(target));
    if (notes.contains(path))
        return path;
    if (notes.contains(path + ".md"))
        return path + ".md";
    return wiki ? aliases.value(stem(target).toCaseFolded()) : QString();
}

bool NoteIndex::linksTo(const IndexedNote &source, const QString &target) const {
    if (target.isEmpty() || source.path == target)
        return false;
    for (const auto &link : source.metadata.links)
        if (resolve(link.target, source.path, link.wiki) == target)
            return true;
    return false;
}
