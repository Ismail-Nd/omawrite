#pragma once

#include "markdownmetadata.h"
#include <QDateTime>
#include <QMap>
#include <QSet>
#include <QVariantMap>

struct IndexedNote {
    QString path, relativePath, folder, title, text;
    QString foldedText;
    MarkdownMetadata metadata;
    int words = 0;
    QDateTime modified;
    qint64 size = 0;

    QVariantMap row(bool pinned = false) const;
    QVariantMap search(const QString &foldedQuery, bool pinned = false) const;
    int score(const QString &foldedQuery) const;
};

// An implicitly shared snapshot. Only the indexing worker mutates its copy.
// The CLI uses the same parser, matching and link resolution without a window.
struct NoteIndex {
    QString root;
    QMap<QString, IndexedNote> notes;
    QSet<QString> folders;
    QString error;

    void update(const QSet<QString> &files = {}, const QSet<QString> &directories = {});
    QString resolve(QString target, const QString &source = {}, bool wiki = true) const;
    bool linksTo(const IndexedNote &source, const QString &target) const;
    static bool inside(const QString &root, const QString &path);

private:
    QHash<QString, QString> aliases;
    void readNote(const QString &path);
};
