#include "markdownmetadata.h"
#include "markdownhighlighter.h"

#include <QRegularExpression>

namespace {
void addTags(QStringList &tags, const QString &value) {
    static const QRegularExpression tagPattern(QStringLiteral("[\\p{L}\\p{N}_][\\p{L}\\p{M}\\p{N}_/-]*"));
    auto it = tagPattern.globalMatch(value);
    while (it.hasNext()) {
        const QString tag = it.next().captured().toCaseFolded();
        if (!tags.contains(tag))
            tags.append(tag);
    }
}

void parseProse(MarkdownMetadata &data, QString line, int start) {
    if (!line.contains('[') && !line.contains('#'))
        return;
    for (const auto &span : MarkdownHighlighter::codeSpans(line))
        line.replace(span.start, span.length, QString(span.length, ' '));

    // Keep the exact target offsets so a rename can preserve aliases, fragments,
    // indentation and surrounding Markdown without reserializing the document.
    static const QRegularExpression links(QStringLiteral(
        R"re((?<!\\)\[\[\s*([^\]#|]+?)(?:\s*[#|][^\]]*)?\s*\]\]|(?<![!\\])\[[^\]]*\]\(\s*(?:<([^>]+)>|((?:\\.|\([^()]*\)|[^()])+?))(?:\s+"[^"]*")?\s*\))re"));
    auto matches = links.globalMatch(line);
    while (matches.hasNext()) {
        const auto match = matches.next();
        const int group = match.hasCaptured(1) ? 1 : match.hasCaptured(2) ? 2 : 3;
        data.links.append({match.captured(group), start + int(match.capturedStart(group)), group == 1});
    }
    static const QRegularExpression tags(QStringLiteral(
        R"((?:^|[\s(,>])#([\p{L}\p{N}_][\p{L}\p{M}\p{N}_/-]*))"));
    matches = tags.globalMatch(line);
    while (matches.hasNext())
        addTags(data.tags, matches.next().captured(1));
}
}

MarkdownMetadata MarkdownMetadata::parse(const QString &text, bool outlineOnly) {
    MarkdownMetadata result;
    static const QRegularExpression frontMatterEnd(QStringLiteral("\n(?:---|\\.\\.\\.)[ \\t]*\\r?(?:\n|$)"));
    static const QRegularExpression heading(QStringLiteral("^ {0,3}(#{1,6})[ \\t]+(.+?)(?:[ \\t]+#+)?[ \\t]*$"));
    static const QRegularExpression underline(QStringLiteral("^ {0,3}(=+|-+)[ \\t]*$"));
    int body = 0;
    if (text.startsWith("---\n") || text.startsWith("---\r\n")) {
        const auto end = frontMatterEnd.match(text);
        if (end.hasMatch())
            body = end.capturedEnd();
    }

    int fence = 0;
    QChar marker;
    bool tagList = false;
    QString preceding;
    int precedingStart = 0;
    for (int start = 0, next; start < text.size(); start = next) {
        const int newline = text.indexOf('\n', start);
        next = newline < 0 ? text.size() : newline + 1;
        QString line = text.mid(start, newline < 0 ? -1 : newline - start);
        if (line.endsWith('\r'))
            line.chop(1);
        if (start < body) {
            if (outlineOnly)
                continue;
            const QString trimmed = line.trimmed();
            if (trimmed.startsWith("tags:", Qt::CaseInsensitive)) {
                addTags(result.tags, trimmed.mid(5));
                tagList = true;
            } else if (tagList && trimmed.startsWith("- ")) {
                addTags(result.tags, trimmed.mid(2));
            } else {
                tagList = false;
            }
            continue;
        }
        if (fence) {
            if (MarkdownHighlighter::closesFence(line, fence, marker))
                fence = 0;
            continue;
        }
        fence = MarkdownHighlighter::openingFenceLength(line);
        if (fence) {
            marker = line.trimmed().front();
            preceding.clear();
            continue;
        }
        const auto title = heading.match(line);
        const auto setext = underline.match(line);
        if (title.hasMatch()) {
            result.outline.append(QVariantMap{{"title", title.captured(2).trimmed()},
                                              {"level", int(title.capturedLength(1))},
                                              {"position", start}});
            preceding.clear();
        } else if (setext.hasMatch() && !preceding.isEmpty()) {
            result.outline.append(QVariantMap{{"title", preceding},
                                              {"level", setext.captured(1).startsWith('=') ? 1 : 2},
                                              {"position", precedingStart}});
            if (result.snippet == preceding)
                result.snippet.clear();
            preceding.clear();
        } else {
            preceding = line.trimmed();
            precedingStart = start;
            if (!outlineOnly && result.snippet.isEmpty())
                result.snippet = preceding.left(180);
        }
        if (!outlineOnly)
            parseProse(result, line, start);
    }
    return result;
}
