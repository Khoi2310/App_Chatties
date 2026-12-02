#include "messagemodel.h"

MessageModel::MessageModel(QObject* parent)
    : QAbstractListModel(parent)
{}

int MessageModel::rowCount(const QModelIndex& parent) const {
    if (parent.isValid()) return 0;
    return items_.size();
}

int MessageModel::indexOfMessage(int id) const {
    for (int i = 0; i < items_.size(); ++i)
        if (items_[i].id == id) return i;
    return -1;
}

int MessageModel::firstMessageId() const {
    return items_.isEmpty() ? 0 : items_.first().id;
}

int MessageModel::lastMessageId() const {
    return items_.isEmpty() ? 0 : items_.last().id;
}

QVariantMap MessageModel::getRow(int row) const {
    QVariantMap m;
    if (row < 0 || row >= items_.size()) return m;
    const Item& it = items_.at(row);
    m["messageId"]     = it.id;
    m["username"]      = it.username;
    m["content"]       = it.content;
    m["timestamp"]     = it.timestamp;
    m["authorId"]      = it.authorId;
    m["replyToId"]     = it.replyToId;
    m["replyUsername"] = it.replyUsername;
    m["replyExcerpt"]  = it.replyExcerpt;
    m["edited"]        = (it.editedAt != 0);
    m["deleted"]       = it.deleted;
    m["avatarUrl"]     = it.avatarUrl;
    m["forwardedFrom"] = it.forwardedFrom;
    return m;
}

QVariant MessageModel::data(const QModelIndex& index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= items_.size())
        return {};

    const Item& it = items_.at(index.row());
    switch (role) {
        case UsernameRole:      return it.username;
        case ContentRole:       return it.content;
        case TimestampRole:     return it.timestamp;
        case AuthorIdRole:      return it.authorId;
        case MessageIdRole:     return it.id;
        case ReplyToIdRole:     return it.replyToId;
        case ReplyUsernameRole: return it.replyUsername;
        case ReplyExcerptRole:  return it.replyExcerpt;
        case EditedRole:        return it.editedAt != 0;
        case DeletedRole:       return it.deleted;
        case ReactionsRole:     return it.reactions;
        case AttachmentsRole:   return it.attachments;
        case AvatarUrlRole:     return it.avatarUrl;
        case ForwardedFromRole: return it.forwardedFrom;
        case MentionsRole:      return it.mentions;
        default:                return {};
    }
}

QHash<int, QByteArray> MessageModel::roleNames() const {
    return {
        { UsernameRole,      "username"      },
        { ContentRole,       "content"       },
        { TimestampRole,     "timestamp"     },
        { AuthorIdRole,      "authorId"      },
        { MessageIdRole,     "messageId"     },
        { ReplyToIdRole,     "replyToId"     },
        { ReplyUsernameRole, "replyUsername" },
        { ReplyExcerptRole,  "replyExcerpt"  },
        { EditedRole,        "edited"        },
        { DeletedRole,       "deleted"       },
        { ReactionsRole,     "reactions"     },
        { AttachmentsRole,   "attachments"   },
        { AvatarUrlRole,     "avatarUrl"     },
        { ForwardedFromRole, "forwardedFrom" },
        { MentionsRole,      "mentions"      }
    };
}

static QVariantList reactionsFromJson(const QJsonArray& arr) {
    QVariantList list;
    for (const auto& v : arr) {
        const QJsonObject o = v.toObject();
        QVariantMap m;
        m["emoji"] = o.value("emoji").toString();
        m["count"] = o.value("count").toInt();
        list.append(m);
    }
    return list;
}

static QVariantList attachmentsFromJson(const QJsonArray& arr) {
    QVariantList list;
    for (const auto& v : arr) {
        const QJsonObject o = v.toObject();
        QVariantMap m;
        m["url"]      = o.value("url").toString();
        m["kind"]     = o.value("kind").toString();
        m["filename"] = o.value("filename").toString();
        m["size"]     = o.value("size").toInt();
        list.append(m);
    }
    return list;
}

static QVariantList mentionsFromJson(const QJsonArray& arr) {
    QVariantList list;
    for (const auto& v : arr) {
        list.append(v.toInt());
    }
    return list;
}

static MessageModel::Item itemFromJson(const QJsonObject& o) {
    MessageModel::Item it;
    it.id            = o.value("id").toInt();
    it.username      = o.value("username").toString();
    it.content       = o.value("content").toString();
    it.timestamp     = static_cast<qint64>(o.value("timestamp").toDouble());
    it.authorId      = o.value("author_id").toInt();
    it.replyToId     = o.value("reply_to_id").toInt();
    it.replyUsername = o.value("reply_username").toString();
    it.replyExcerpt  = o.value("reply_excerpt").toString();
    it.editedAt      = static_cast<qint64>(o.value("edited_at").toDouble());
    it.deleted       = o.value("deleted").toBool();
    it.reactions     = reactionsFromJson(o.value("reactions").toArray());
    it.attachments   = attachmentsFromJson(o.value("attachments").toArray());
    it.avatarUrl     = o.value("avatar_url").toString();
    it.forwardedFrom = o.value("forwarded_from").toString();
    it.mentions      = mentionsFromJson(o.value("mentions").toArray());
    return it;
}

void MessageModel::appendMessage(const QJsonObject& msg) {
    beginInsertRows(QModelIndex(), items_.size(), items_.size());
    items_.push_back(itemFromJson(msg));
    endInsertRows();
    emit countChanged();
}

void MessageModel::loadHistory(const QJsonArray& messages) {
    beginResetModel();
    items_.clear();
    items_.reserve(messages.size());
    for (const auto& v : messages) {
        items_.push_back(itemFromJson(v.toObject()));
    }
    endResetModel();
    emit countChanged();
}

void MessageModel::prependHistory(const QJsonArray& messages) {
    if (messages.isEmpty()) return;
    QVector<Item> older;
    older.reserve(messages.size());
    for (const auto& v : messages) {
        Item it = itemFromJson(v.toObject());
        if (indexOfMessage(it.id) < 0) {
            older.push_back(std::move(it));
        }
    }
    if (older.isEmpty()) return;
    beginInsertRows(QModelIndex(), 0, older.size() - 1);
    for (int i = older.size() - 1; i >= 0; --i) {
        items_.prepend(older[i]);
    }
    endInsertRows();
    emit countChanged();
}

void MessageModel::clear() {
    beginResetModel();
    items_.clear();
    endResetModel();
    emit countChanged();
}

void MessageModel::updateMessage(int id, const QString& content, qint64 editedAt) {
    for (int i = 0; i < items_.size(); ++i) {
        if (items_[i].id == id) {
            items_[i].content  = content;
            items_[i].editedAt = editedAt;
            emit dataChanged(index(i), index(i), { ContentRole, EditedRole });
            return;
        }
    }
}

void MessageModel::markDeleted(int id) {
    for (int i = 0; i < items_.size(); ++i) {
        if (items_[i].id == id) {
            items_[i].deleted = true;
            items_[i].content.clear();
            items_[i].attachments.clear();
            emit dataChanged(index(i), index(i),
                             { ContentRole, DeletedRole, AttachmentsRole });
        }
        if (items_[i].replyToId == id && items_[i].replyExcerpt != QStringLiteral("[deleted]")) {
            items_[i].replyExcerpt = QStringLiteral("[deleted]");
            emit dataChanged(index(i), index(i), { ReplyExcerptRole });
        }
    }
}

void MessageModel::setReactions(int id, const QVariantList& reactions) {
    for (int i = 0; i < items_.size(); ++i) {
        if (items_[i].id == id) {
            items_[i].reactions = reactions;
            emit dataChanged(index(i), index(i), { ReactionsRole });
            return;
        }
    }
}
