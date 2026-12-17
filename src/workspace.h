#pragma once
#include "backend.h"
#include <QAbstractListModel>
#include <QFileSystemWatcher>
#include <QSet>
#include <QUrl>
#include <QVariantList>
class Backend;
class Workspace : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int activeIndex READ activeIndex WRITE setActiveIndex NOTIFY activeChanged)
    Q_PROPERTY(Backend *activeBackend READ activeBackend NOTIFY activeChanged)
    Q_PROPERTY(QUrl folder READ folder WRITE setFolder NOTIFY folderChanged)
    Q_PROPERTY(QString folderName READ folderName NOTIFY folderChanged)
    Q_PROPERTY(QString folderPath READ folderPath NOTIFY folderChanged)
    Q_PROPERTY(QVariantList files READ files NOTIFY filesChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
  public:
    explicit Workspace(Backend *initial);
    enum { DocumentRole = Qt::UserRole + 1, TitleRole, DirtyRole };
    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    int activeIndex() const { return m_active; }
    Backend *activeBackend() const;
    void setActiveIndex(int index);
    static QUrl configuredFolder();
    QUrl folder() const { return m_folder; }
    QString folderName() const;
    QString folderPath() const { return m_folder.toLocalFile(); }
    void setFolder(const QUrl &folder);
    QVariantList files() const { return m_files; }
    QString status() const { return m_status; }
    Q_INVOKABLE void newTab(const QUrl &url = {});
    Q_INVOKABLE void openFile(const QUrl &url);
    Q_INVOKABLE void documentReady(int index);
    Q_INVOKABLE void removeTab(int index);
    Q_INVOKABLE void toggleFolder(const QString &path);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE bool createEntry(QString name, bool directory);
    Q_INVOKABLE bool moveFile(const QString &sourcePath, const QString &destinationFolder);
    bool relocateFile(const QString &source, const QString &folder, const QString &name);
    int tabForPath(const QString &path) const;
    Backend *documentAt(int index) const { return m_tabs.at(index).document; }
  signals:
    void fileMoved(const QString &oldPath, const QString &newPath);
    void activeChanged();
    void folderChanged();
    void filesChanged();
    void statusChanged();

  private:
    void append(Backend *document, const QUrl &url = {});
    void scan(const QString &path, int depth);
    void error(const QString &message);
    struct Tab {
        Backend *document;
        QUrl pending;
    };
    QList<Tab> m_tabs;
    int m_active = -1;
    QUrl m_folder;
    QVariantList m_files;
    QSet<QString> m_expanded;
    QFileSystemWatcher m_watcher;
    QString m_status;
};
