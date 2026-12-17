#include "cli.h"

#include "markdownhighlighter.h"
#include "noteindex.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QTextStream>
#include <QUrl>

QString Cli::usage() {
    return QStringLiteral(
        "Usage: omawrite [FILE]\n"
        "       omawrite notes list [--json]\n"
        "       omawrite notes search <query> [--json]\n"
        "       omawrite notes backlinks <file> [--json]\n"
        "\n"
        "Opens FILE, a Markdown file, or an empty document without one. Omawrite\n"
        "is a graphical app and keeps running until its window is closed.\n"
        "\n"
        "Options:\n"
        "  -h, --help     Show this message and exit\n"
        "  -v, --version  Show the version and exit\n");
}

std::optional<int> Cli::handleArguments(const QStringList &arguments, const QString &version) {
    if (arguments.size() < 2)
        return std::nullopt;

    const QString &first = arguments.at(1);
    if (first == "notes") {
        QTextStream out(stdout), err(stderr);
        return runNotes(arguments.mid(2), out, err);
    }
    if (first == QLatin1String("-h") || first == QLatin1String("--help")) {
        QTextStream(stdout) << usage();
        return 0;
    }
    if (first == QLatin1String("-v") || first == QLatin1String("--version")) {
        QTextStream(stdout) << QStringLiteral("omawrite %1\n").arg(version);
        return 0;
    }

    return std::nullopt;
}

std::optional<int> Cli::handleArguments(int argc, char *argv[], const QString &version) {
    QStringList arguments;
    arguments.reserve(argc);
    for (int index = 0; index < argc; ++index)
        arguments.append(QString::fromLocal8Bit(argv[index]));

    if (arguments.value(1) == "notes" && !QCoreApplication::instance()) {
        QCoreApplication app(argc, argv);
        app.setOrganizationName("Omacom");
        app.setApplicationName("omawrite");
        return handleArguments(arguments, version);
    }
    return handleArguments(arguments, version);
}

int Cli::runNotes(QStringList arguments, QTextStream &out, QTextStream &err) {
    const bool json = arguments.removeAll("--json") > 0;
    const auto fail = [&](const QString &message) {
        err << message << '\n';
        return 1;
    };
    const QString command = arguments.value(0);
    const QString value = arguments.value(1);
    if (!(command == "list" && arguments.size() == 1) &&
        !((command == "search" || command == "backlinks") && arguments.size() == 2 &&
          !value.trimmed().isEmpty()))
        return fail(usage());

    NoteIndex index;
    index.root = QSettings().value("workspace/folder").toUrl().toLocalFile();
    if (index.root.isEmpty() || !QFileInfo(index.root).isDir())
        return fail("Choose a notes folder in Omawrite first.");
    index.update();
    if (!index.error.isEmpty())
        return fail(index.error);
    const QString target = command == "backlinks" ? index.resolve(value) : QString();
    if (command == "backlinks" && target.isEmpty())
        return fail("Note not found: " + value);
    const QString query = MarkdownHighlighter::searchFolded(value);
    QJsonArray rows;
    for (const auto &note : std::as_const(index.notes)) {
        if (command == "backlinks" && !index.linksTo(note, target))
            continue;
        auto row = command == "search" ? note.search(query) : note.row();
        if (row.isEmpty())
            continue;
        if (json) {
            row.remove("pinned");
            rows.append(QJsonObject::fromVariantMap(row));
        } else {
            out << note.relativePath << '\t' << note.title;
            if (command == "search")
                out << '\t' << row.value("snippet").toString();
            out << '\n';
        }
    }
    if (json)
        out << QString::fromUtf8(QJsonDocument(rows).toJson(QJsonDocument::Compact)) << '\n';
    return 0;
}
