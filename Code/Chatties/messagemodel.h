#pragma once
#include <QAbstractListModel>
#include <QJsonObject>
#include <QJsonArray>
#include <QVector>
#include <QVariantList>
#include <QVariantMap>

class MessageModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)

public:
    enum Roles {
        UsernameRole = Qt::UserRole + 1,
        ContentRole,
        TimestampRole,
        AuthorIdRole,
        MessageIdRole,
        ReplyToIdRole,
        ReplyUsernameRole,
        ReplyExcerptRole,
        EditedRole,
        DeletedRole,
        ReactionsRole,
        AttachmentsRole,
        AvatarUrlRole,
        ForwardedFromRole,
        MentionsRole
    };

    struct Item {
        int     id        = 0;
        QString username;
        QString content;
        qint64  timestamp = 0;
        int     authorId  = 0;
        int     replyToId = 0;
        QString replyUsername;
        QString replyExcerpt;
        qint64  editedAt  = 0;
        bool    deleted   = false;
        QVariantList reactions;    // [{emoji, count}]
        QVariantList attachments;  // [{url, kind, filename, size}]
        QString avatarUrl;
        QString forwardedFrom;     // tên tác giả gốc nếu là tin chuyển tiếp
        QVariantList mentions;     // [userId, ...]
    };

    explicit MessageModel(QObject* parent = nullptr);

    int rowCount(const QModelIndex& parent = QModelIndex()) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    Q_INVOKABLE int indexOfMessage(int id) const;
    Q_INVOKABLE int firstMessageId() const;
    Q_INVOKABLE int lastMessageId() const;
    Q_INVOKABLE QVariantMap getRow(int row) const;

signals:
    void countChanged();

public slots:
    void appendMessage(const QJsonObject& msg);
    void loadHistory(const QJsonArray& messages);
    void prependHistory(const QJsonArray& messages);
    void clear();
    void updateMessage(int id, const QString& content, qint64 editedAt);
    void markDeleted(int id);
    void setReactions(int id, const QVariantList& reactions);

private:
    QVector<Item> items_;
};
