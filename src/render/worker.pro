TEMPLATE = app
TARGET = omawrite-render
QT += gui webenginecore
CONFIG += c++17 release
DESTDIR = ..
SOURCES += worker.cpp
RESOURCES += worker.qrc
