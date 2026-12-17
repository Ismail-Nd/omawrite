#pragma once

#include <QStringList>
#include <QVariantList>

struct MarkdownMetadata {
    struct Link {
        QString target;
        int position;
        bool wiki;
    };
    QVariantList outline;
    QString snippet;
    QStringList tags;
    QList<Link> links;

    static MarkdownMetadata parse(const QString &text, bool outlineOnly = false);
};
