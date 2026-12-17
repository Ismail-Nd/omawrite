#include "renderservice.h"
#include "markdownhighlighter.h"
#include "markdownmetadata.h"

#include <QAbstractTextDocumentLayout>
#include <QApplicationStatic>
#include <QTextDocument>
#include <QTextCursor>
#include <QCache>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTextLayout>
#include <QThread>
#include <QtQml/qqml.h>

namespace {
void registerRenderer() {
    qmlRegisterType<RenderService>("Omawrite.Editor", 1, 0, "RenderService");
}
Q_COREAPP_STARTUP_FUNCTION(registerRenderer)

QString workerPath() {
    return QCoreApplication::applicationDirPath() + "/omawrite-render";
}

struct Result {
    QUrl image;
    QSize size;
    QString error;
};

// All file access and blocking IPC are confined to this thread. Only one
// snippet is in flight, even when several panes are opening the same note.
class WorkerClient : public QObject {
    QProcess process{this};
    QTimer idle{this};
public:
    WorkerClient() {
        idle.setSingleShot(true);
        connect(&idle, &QTimer::timeout, this, &WorkerClient::stop);
        process.setStandardErrorFile(QProcess::nullDevice());
    }
    void stop() {
        if (process.state() == QProcess::NotRunning) return;
        process.kill();
        process.waitForFinished();
    }
    Result run(const QByteArray &key, const QByteArray &request) {
        const auto root = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + "/render";
        const auto path = root + "/" + key + ".svg";
        if (QFile::exists(path)) {
            QImageReader reader(path);
            const auto size = reader.size();
            if (size.isValid()) return {QUrl::fromLocalFile(path), size, {}};
        }
        if (!RenderService::available()) return {};
        if (process.state() == QProcess::NotRunning) {
            auto env = QProcessEnvironment::systemEnvironment();
            env.insert("QT_QPA_PLATFORM", "offscreen");
            process.setProcessEnvironment(env);
            process.start(workerPath(), QStringList());
            if (!process.waitForStarted()) return {};
        }
        idle.start(60000);
        process.write(request + '\n');
        QDeadlineTimer deadline(15000);
        while (!process.canReadLine()) {
            if (thread()->isInterruptionRequested() || deadline.hasExpired()
                || process.state() == QProcess::NotRunning) {
                stop();
                return {};
            }
            process.waitForReadyRead(100);
        }
        auto response = QJsonDocument::fromJson(process.readLine()).object();
        auto svg = response["svg"].toString().toUtf8();
        if (svg.isEmpty()) return {{}, {}, response["error"].toString()};
        QDir().mkpath(root);
        QSaveFile file(path);
        if (!file.open(QIODevice::WriteOnly) || file.write(svg) != svg.size() || !file.commit()) return {};
        return {QUrl::fromLocalFile(path), QImageReader(path).size(), {}};
    }
};

class Queue : public QObject {
    Q_OBJECT
    QThread thread;
    WorkerClient *client = new WorkerClient;
    QSet<QByteArray> pending;
    QCache<QByteArray, Result> cache{256};
public:
    Queue() {
        client->moveToThread(&thread);
        connect(&thread, &QThread::finished, client, &QObject::deleteLater);
        thread.start();
    }
    ~Queue() {
        thread.requestInterruption();
        QMetaObject::invokeMethod(client, &WorkerClient::stop, Qt::BlockingQueuedConnection);
        thread.quit();
        thread.wait();
    }

    const Result *lookup(const QByteArray &key, const QByteArray &job) {
        if (auto hit = cache.object(key)) return hit;
        if (pending.contains(key)) return nullptr;
        pending.insert(key);
        QMetaObject::invokeMethod(client, [this, key, job] {
            if (thread.isInterruptionRequested()) return;
            const auto result = client->run(key, job);
            QMetaObject::invokeMethod(this, [this, key, result] {
                cache.insert(key, new Result(result));
                pending.remove(key);
                emit finished(key);
            });
        });
        return nullptr;
    }
signals:
    void finished(QByteArray key);
};
Q_APPLICATION_STATIC(Queue, queue)
}

bool RenderService::available() {
#ifdef OMAWRITE_RENDER_WORKER
    return !qEnvironmentVariableIsSet("OMAWRITE_DISABLE_RENDER")
        && QFileInfo(workerPath()).isExecutable()
        && !QStandardPaths::findExecutable("pdftocairo").isEmpty();
#else
    return false;
#endif
}

RenderService::RenderService(QObject *parent) : QObject(parent) {
    m_debounce.setSingleShot(true);
    m_refresh.setSingleShot(true);
    connect(&m_debounce, &QTimer::timeout, this, &RenderService::request);
    connect(&m_refresh, &QTimer::timeout, this, &RenderService::refresh);
}

void RenderService::theme(QColor ink, QColor accent, QColor paper) {
    if (ink == m_ink && accent == m_accent && paper == m_paper) return;
    m_ink = ink;
    m_accent = accent;
    m_paper = paper;
    if (!m_items.isEmpty()) m_debounce.start(100);
}

void RenderService::setSource(const QString &text) {
    if (m_source == text) return;
    m_source = text;
    m_debounce.stop();
    // The reader needs offsets immediately. Live waits until typing settles.
    if (!m_doc) parse();
    else if (!m_items.isEmpty() || text.contains('$') || text.contains("mermaid", Qt::CaseInsensitive))
        m_debounce.start(160);
    emit sourceChanged();
}

void RenderService::parse() {
    m_masked = m_source;
    m_items.clear();
    if (!m_source.contains('$') && !m_source.contains("mermaid", Qt::CaseInsensitive)) return;
    const auto meta = MarkdownMetadata::parse(m_source);
    auto add = [&](int start, int end, QString kind, QString text) {
        if (text.trimmed().isEmpty() || text.size() > 50000) return;
        // Keep the exact UTF-16 length so task and heading offsets survive
        // md4c. Never interpolate formula text into HTML.
        const auto marker = u'\ue100' + QString::number(m_items.size(), 36) + u'\ue102';
        if (marker.size() > end - start) return;
        m_masked.replace(start, end - start, marker.leftJustified(end - start, u'\ue101'));
        m_items.append({start, end, kind, text, marker, {}, {}, {}, {}});
    };
    static const QRegularExpression fence(R"(^ {0,3}(`{3,}|~{3,})[ \t]*mermaid[ \t]*\r?\n([\s\S]*?)\n {0,3}(`{3,}|~{3,})\s*$)",
                                           QRegularExpression::CaseInsensitiveOption);
    for (const auto &range : meta.code) {
        auto match = fence.matchView(QStringView(m_source).mid(range.start, range.length));
        if (match.hasMatch())
            add(range.start, range.start + range.length, "mermaid", match.captured(2));
    }
    static const QRegularExpression formula(
        R"((?<![\\$])(?:\$\$((?:\\.|[^$\\])+)\$\$|\$(?!\s)((?:\\.|[^$\\\n])+?)(?<!\s)\$(?!\d))(?!\$))");
    for (const auto &m : formula.globalMatch(m_source, meta.body)) {
        const int start = m.capturedStart(), end = m.capturedEnd();
        if (std::any_of(meta.code.cbegin(), meta.code.cend(), [&](const auto &r) {
                return start < r.start + r.length && end > r.start;
            })) continue;
        const bool display = m.capturedStart(1) >= 0;
        add(start, end, display ? "display" : "inline", m.captured(display ? 1 : 2).trimmed());
    }
    if (!m_doc && !m_items.isEmpty()) m_debounce.start(0);
}

void RenderService::request() {
    if (m_doc) parse();
    if (!m_items.isEmpty() && available()) {
        disconnect(queue, nullptr, this, nullptr);
        connect(queue, &Queue::finished, this, [this](const QByteArray &key) {
            for (auto &item : m_items) {
                if (item.key != key) continue;
                const auto *result = queue->lookup(key, {});
                item.image = result->image;
                item.size = result->size;
                item.error = result->error;
            }
            ++m_revision;
            emit ready();
            m_refresh.start();
        });
        for (auto &item : m_items) {
            QJsonObject job{{"source", item.text}, {"kind", item.kind}, {"ink", m_ink.name()},
                            {"accent", m_accent.name()}, {"paper", m_paper.name()}, {"version", 1}};
            const auto bytes = QJsonDocument(job).toJson(QJsonDocument::Compact);
            item.key = QCryptographicHash::hash(bytes, QCryptographicHash::Sha256).toHex();
            if (const auto *result = queue->lookup(item.key, bytes)) {
                item.image = result->image;
                item.size = result->size;
                item.error = result->error;
            }
        }
    }
    ++m_revision;
    emit ready();
    m_refresh.start();
}

QSizeF RenderService::Snippet::scaled(int base, int width, int limit) const {
    if (size.isEmpty()) return {};
    const double scale = kind == "mermaid" ? base / 16. : base / 20.;
    const double bound = kind == "inline" ? base * 1.55 : limit;
    return QSizeF(size) * std::min({scale, double(width) / size.width(), bound / size.height()});
}

QVariantMap RenderService::expand(QVariantMap page, int base, int width, int limit, int) const {
    if (m_items.isEmpty()) return page;
    QString html = page.value("html").toString();
    for (const auto &item : m_items) {
        QString tag;
        const bool block = item.kind != "inline";
        if (item.image.isEmpty()) {
            const auto code = m_source.mid(item.start, item.end - item.start).toHtmlEscaped().replace("\n", "<br>");
            tag = "<code>" + code + "</code>";
            if (!item.error.isEmpty())
                tag += "<br><span style=\"color:" + m_accent.name() + "\">" + item.error.toHtmlEscaped() + "</span>";
        } else {
            const auto size = item.scaled(base, width, limit).toSize();
            tag = QString("<img src=\"%1\" width=\"%2\" height=\"%3\" style=\"vertical-align:middle\">")
                      .arg(item.image.toString(QUrl::FullyEncoded).toHtmlEscaped()).arg(size.width()).arg(size.height());
        }
        const auto marker = item.marker.leftJustified(item.end - item.start, u'\ue101');
        if (block && html.contains("<p>" + marker + "</p>")) {
            html.replace("<p>" + marker + "</p>", "<p align=\"center\" style=\"line-height:normal\">" + tag + "</p>");
        } else html.replace(marker, block ? "<br>" + tag + "<br>" : tag);
    }
    page.insert("html", html);
    return page;
}

void RenderService::layout(QQuickTextDocument *, int, int, int) {}
void RenderService::refresh() {}

#include "renderservice.moc"
