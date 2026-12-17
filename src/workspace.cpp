#include "workspace.h"
#include "atomicrename.h"
#include "backend.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSettings>
#include <QTimer>
#include <QWindow>

Workspace::Workspace(Backend *initial) : QAbstractListModel(initial) {
    append(initial);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this,
            [this] { QTimer::singleShot(100, this, &Workspace::refresh); });
    const QUrl saved = configuredFolder();
    if (saved.isLocalFile() && QFileInfo(saved.toLocalFile()).isDir())
        setFolder(saved);
}
int Workspace::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_tabs.size();
}
QVariant Workspace::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_tabs.size())
        return {};
    auto *b = m_tabs.at(index.row()).document;
    if (role == DocumentRole)
        return QVariant::fromValue(b);
    if (role == TitleRole)
        return b->fileName();
    if (role == DirtyRole)
        return b->modified();
    return {};
}
QHash<int, QByteArray> Workspace::roleNames() const {
    return {{DocumentRole, "document"}, {TitleRole, "tabTitle"}, {DirtyRole, "dirty"}};
}
Backend *Workspace::activeBackend() const {
    return m_active >= 0 && m_active < m_tabs.size() ? m_tabs.at(m_active).document : nullptr;
}
void Workspace::setActiveIndex(int index) {
    if (index < 0 || index >= m_tabs.size() || m_active == index)
        return;
    m_active = index;
    emit activeChanged();
}
void Workspace::append(Backend *document, const QUrl &url) {
    const int row = m_tabs.size();
    beginInsertRows({}, row, row);
    m_tabs.append({document, url});
    endInsertRows();
    const auto changed = [this, document] {
        for (int i = 0; i < m_tabs.size(); ++i)
            if (m_tabs[i].document == document) {
                emit dataChanged(index(i), index(i));
                break;
            }
    };
    connect(document, &Backend::fileUrlChanged, this, changed);
    connect(document, &Backend::modifiedChanged, this, changed);
    setActiveIndex(row);
}
void Workspace::newTab(const QUrl &url) {
    auto *b = new Backend(this);
    if (auto *initial = qobject_cast<Backend *>(parent())) {
        b->setDarkMode(initial->darkMode());
        b->setDesktopTextScale(initial->m_desktopTextScale);
        connect(initial, &Backend::darkModeChanged, b,
                [initial, b] { b->setDarkMode(initial->darkMode()); });
        connect(initial, &Backend::textScaleChanged, b, [initial, b] {
            b->setDesktopTextScale(initial->m_desktopTextScale);
            b->setTextZoom(initial->m_textZoom);
        });
        connect(b, &Backend::textScaleChanged, initial,
                [initial, b] { initial->setTextZoom(b->m_textZoom); });
        connect(initial, &Backend::editorFontChanged, b,
                [initial, b] { b->setEditorFont(initial->editorFont()); });
        connect(b, &Backend::editorFontChanged, initial,
                [initial, b] { initial->setEditorFont(b->editorFont()); });
        b->setParentWindow(initial->parentWindow());
    }
    append(b, url);
}
void Workspace::openFile(const QUrl &url) {
    if (!url.isLocalFile())
        return;
    const QString path = QFileInfo(url.toLocalFile()).absoluteFilePath();
    for (int i = 0; i < m_tabs.size(); ++i) {
        const auto candidate =
            m_tabs[i].pending.isEmpty() ? m_tabs[i].document->fileUrl() : m_tabs[i].pending;
        if (candidate.isLocalFile() &&
            QFileInfo(candidate.toLocalFile()).absoluteFilePath() == path) {
            setActiveIndex(i);
            return;
        }
    }
    newTab(QUrl::fromLocalFile(path));
}
void Workspace::documentReady(int index) {
    if (index < 0 || index >= m_tabs.size())
        return;
    const QUrl pending = m_tabs[index].pending;
    m_tabs[index].pending = QUrl();
    if (!pending.isEmpty()) {
        auto *b = m_tabs[index].document;
        if (b->modified()) {
            openFile(pending);
            return;
        }
        b->openOrStartFile(pending);
    }
}
void Workspace::removeTab(int row) {
    if (row < 0 || row >= m_tabs.size())
        return;
    auto *b = m_tabs[row].document;
    b->discardRecovery();
    beginRemoveRows({}, row, row);
    m_tabs.removeAt(row);
    endRemoveRows();
    // The first backend owns the workspace and must live as long as the window.
    if (b != parent())
        b->deleteLater();
    if (m_active > row)
        --m_active;
    else if (m_active >= m_tabs.size())
        m_active = m_tabs.size() - 1;
    emit activeChanged();
}
QString Workspace::folderName() const { return QFileInfo(m_folder.toLocalFile()).fileName(); }
QUrl Workspace::configuredFolder() {
    const auto folder = qEnvironmentVariable("OMAWRITE_NOTES_FOLDER");
    if (folder.isEmpty())
        return QSettings().value("workspace/folder").toUrl();
    const QFileInfo info(folder);
    return info.isDir() ? QUrl::fromLocalFile(info.canonicalFilePath()) : QUrl();
}

void Workspace::setFolder(const QUrl &url) {
    if (!url.isLocalFile() || !QFileInfo(url.toLocalFile()).isDir()) {
        error(tr("Choose an existing local folder."));
        return;
    }
    m_folder = QUrl::fromLocalFile(QFileInfo(url.toLocalFile()).canonicalFilePath());
    m_expanded.clear();
    if (qEnvironmentVariableIsEmpty("OMAWRITE_NOTES_FOLDER"))
        QSettings().setValue("workspace/folder", m_folder);
    m_settingsKey = "notes/" + QString::fromLatin1(
        QCryptographicHash::hash(folderPath().toUtf8(), QCryptographicHash::Sha256).toHex()) + "/";
    QSettings settings;
    m_templateFolder = settings.value(m_settingsKey + "templateFolder", "Templates").toString();
    m_dailyFolder = settings.value(m_settingsKey + "dailyFolder", "Daily").toString();
    m_dailyFormat = settings.value(m_settingsKey + "dailyFormat", "YYYY-MM-DD").toString();
    m_dailyTemplate = settings.value(m_settingsKey + "dailyTemplate", "Daily.md").toString();
    emit folderChanged();
    emit templateSettingsChanged();
    refresh();
}
void Workspace::scan(const QString &path, int depth) {
    if (depth > 32 || m_files.size() > 10000)
        return;
    m_watcher.addPath(path);
    const auto entries = QDir(path).entryInfoList(QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot,
                                                  QDir::DirsFirst | QDir::Name | QDir::IgnoreCase);
    for (const auto &f : entries) {
        if (f.isSymLink())
            continue;
        if (!f.isDir() && !QStringList{"md", "markdown", "txt"}.contains(f.suffix().toLower()))
            continue;
        const bool expanded = m_expanded.contains(f.absoluteFilePath());
        m_files.append(QVariantMap{{"name", f.fileName()},
                                   {"path", f.absoluteFilePath()},
                                   {"url", QUrl::fromLocalFile(f.absoluteFilePath())},
                                   {"directory", f.isDir()},
                                   {"depth", depth},
                                   {"expanded", expanded}});
        if (f.isDir() && expanded)
            scan(f.absoluteFilePath(), depth + 1);
    }
}
void Workspace::refresh() {
    if (!m_watcher.directories().isEmpty())
        m_watcher.removePaths(m_watcher.directories());
    m_files.clear();
    if (!m_folder.isEmpty())
        scan(m_folder.toLocalFile(), 0);
    emit filesChanged();
}
void Workspace::toggleFolder(const QString &path) {
    if (m_expanded.contains(path))
        m_expanded.remove(path);
    else
        m_expanded.insert(path);
    refresh();
}
void Workspace::error(const QString &message) {
    m_status = message;
    emit statusChanged();
}
bool Workspace::createEntry(QString name, bool directory) {
    name = name.trimmed();
    if (m_folder.isEmpty() || name.isEmpty() || QDir::isAbsolutePath(name)) {
        error(tr("Choose a folder and enter a relative name."));
        return false;
    }
    if (!directory && QFileInfo(name).suffix().isEmpty())
        name += ".md";
    const QString root = m_folder.toLocalFile();
    const QString target = QDir::cleanPath(QDir(root).filePath(name));
    if (!target.startsWith(root + "/") || QFileInfo::exists(target)) {
        error(tr("That name already exists or is outside the notes folder."));
        return false;
    }
    // Refuse symlink ancestors, including paths reached through '..'.
    QString ancestor = QFileInfo(target).absolutePath();
    while (ancestor != root && ancestor != "/") {
        if (QFileInfo(ancestor).isSymLink()) {
            error(tr("Choose a location inside the notes folder."));
            return false;
        }
        ancestor = QFileInfo(ancestor).absolutePath();
    }
    if (!QDir().mkpath(directory ? target : QFileInfo(target).absolutePath())) {
        error(tr("Could not create the folder."));
        return false;
    }
    if (!directory) {
        QFile file(target);
        if (!file.open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
            error(tr("Could not create the note."));
            return false;
        }
        file.close();
        openFile(QUrl::fromLocalFile(target));
    }
    // Reveal newly created nested entries.
    ancestor = QFileInfo(target).absolutePath();
    while (ancestor != root && ancestor != "/") {
        m_expanded.insert(ancestor);
        ancestor = QFileInfo(ancestor).absolutePath();
    }
    error("");
    refresh();
    return true;
}

int Workspace::tabForPath(const QString &path) const {
    for (int i = 0; i < m_tabs.size(); ++i) {
        const auto &tab = m_tabs.at(i);
        const QUrl target = tab.pending.isEmpty() ? tab.document->fileUrl() : tab.pending;
        if (target.isLocalFile() && QFileInfo(target.toLocalFile()).absoluteFilePath() == path)
            return i;
    }
    return -1;
}

bool Workspace::moveFile(const QString &sourcePath, const QString &destinationFolder) {
    return relocateFile(sourcePath, destinationFolder, QFileInfo(sourcePath).fileName());
}

bool Workspace::relocateFile(const QString &sourcePath, const QString &destinationFolder,
                             const QString &name) {
    const QString root = m_folder.toLocalFile();
    const QFileInfo source(sourcePath);
    const QFileInfo destination(destinationFolder);
    const auto inside = [&root](const QString &path) {
        return path == root || path.startsWith(root + "/");
    };
    if (name.isEmpty() || name == "." || name == ".." || name.contains('/') ||
        root.isEmpty() || !source.isFile() || source.isSymLink() ||
        !inside(source.canonicalFilePath()) || !destination.isDir() ||
        !inside(destination.canonicalFilePath())) {
        error(tr("Move notes only into folders inside your notes folder."));
        return false;
    }
    const QString oldPath = source.canonicalFilePath();
    const QString folder = destination.canonicalFilePath();
    const QString newPath = QDir(folder).filePath(name);
    if (oldPath == newPath) {
        error("");
        return true;
    }
    if (QFileInfo::exists(newPath) || QFileInfo(newPath).isSymLink()) {
        error(tr("A file with that name already exists in the destination folder. Nothing was moved."));
        return false;
    }
    if (tabForPath(newPath) >= 0) {
        error(tr("The destination is already open in another tab. Close that tab first."));
        return false;
    }
    // Preserve the document and its undo stack while moving its file.
    if (!renameWithoutReplacing(oldPath, newPath)) {
        error(tr("Could not move the note. Check that both folders are writable."));
        return false;
    }
    for (auto &tab : m_tabs) {
        auto *b = tab.document;
        if (tab.pending.isLocalFile() && tab.pending.toLocalFile() == oldPath)
            tab.pending = QUrl::fromLocalFile(newPath);
        if (b->fileUrl().isLocalFile() &&
            QFileInfo(b->fileUrl().toLocalFile()).absoluteFilePath() == oldPath) {
            b->unwatchFiles();
            b->setFileUrl(QUrl::fromLocalFile(newPath));
            b->m_fileMissing = false;
            b->watchCurrentFile();
            if (b->modified())
                b->writeRecovery();
        }
    }
    emit fileMoved(oldPath, newPath);
    QString ancestor = folder;
    while (ancestor != root && ancestor != "/") {
        m_expanded.insert(ancestor);
        ancestor = QFileInfo(ancestor).absolutePath();
    }
    error("");
    refresh();
    return true;
}

void Workspace::setTemplateSetting(QString &setting, const QString &key, QString value) {
    value = value.trimmed();
    while (value.endsWith('/'))
        value.chop(1);
    if (value == setting || folderPath().isEmpty())
        return;
    setting = value;
    if (qEnvironmentVariableIsEmpty("OMARCHY_LOOK_SCREENSHOT"))
        QSettings().setValue(m_settingsKey + key, value);
    emit templateSettingsChanged();
}

void Workspace::setTemplateFolder(const QString &value) {
    setTemplateSetting(m_templateFolder, "templateFolder", value);
}

void Workspace::setDailyFolder(const QString &value) {
    setTemplateSetting(m_dailyFolder, "dailyFolder", value);
}

void Workspace::setDailyFormat(const QString &value) {
    setTemplateSetting(m_dailyFormat, "dailyFormat", value);
}

void Workspace::setDailyTemplate(const QString &value) {
    setTemplateSetting(m_dailyTemplate, "dailyTemplate", value);
}
