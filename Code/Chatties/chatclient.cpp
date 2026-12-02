#include "chatclient.h"
#include <QDebug>
#include <QSettings>
#include <QJsonDocument>
#include <QVariantMap>
#include <QFile>
#include <QFileInfo>
#include <QUrl>
#include <QNetworkRequest>
#include <QNetworkReply>
#include <QFileDialog>
#include <QGuiApplication>
#include <QClipboard>

ChatClient::ChatClient(QObject* parent)
    : QObject(parent)
    , socket_(new QTcpSocket(this))
    , reconnectTimer_(new QTimer(this))
    , netManager_(new QNetworkAccessManager(this))
{
    connect(socket_, &QTcpSocket::connected,
            this,    &ChatClient::onConnected);
    connect(socket_, &QTcpSocket::disconnected,
            this,    &ChatClient::onDisconnected);
    connect(socket_, &QTcpSocket::readyRead,
            this,    &ChatClient::onReadyRead);
    connect(socket_, &QTcpSocket::errorOccurred,
            this,    &ChatClient::onErrorOccurred);

    reconnectTimer_->setInterval(2000);
    connect(reconnectTimer_, &QTimer::timeout,
            this, &ChatClient::tryReconnect);

    QSettings s;
    host_      = s.value("net/host", QStringLiteral("127.0.0.1")).toString();
    port_      = static_cast<quint16>(s.value("net/port", 8080).toInt());
    mediaPort_ = static_cast<quint16>(s.value("net/media_port", 8081).toInt());

    lastUser_ = s.value("auth/username").toString();
    lastPass_ = s.value("auth/password").toString();
}

bool ChatClient::isConnected() const {
    return socket_->state() == QAbstractSocket::ConnectedState;
}

QString ChatClient::mediaBaseUrl() const {
    return QStringLiteral("http://%1:%2").arg(host_).arg(mediaPort_);
}

void ChatClient::connectToServer(const QString& host, quint16 port) {
    host_ = host.trimmed().isEmpty() ? QStringLiteral("127.0.0.1") : host.trimmed();
    port_ = port == 0 ? 8080 : port;
    emit serverEndpointChanged();
    reconnectTimer_->start();
    if (socket_->state() != QAbstractSocket::UnconnectedState) {
        socket_->abort();
    }
    socket_->connectToHost(host_, port_);
}

void ChatClient::connectToConfiguredServer() {
    connectToServer(host_, port_);
}

void ChatClient::setServerEndpoint(const QString& host, int tcpPort, int mediaPort) {
    QString cleanHost = host.trimmed().isEmpty() ? QStringLiteral("127.0.0.1") : host.trimmed();
    quint16 cleanPort = (tcpPort > 0 && tcpPort <= 65535) ? static_cast<quint16>(tcpPort) : 8080;
    quint16 cleanMedia = (mediaPort > 0 && mediaPort <= 65535) ? static_cast<quint16>(mediaPort) : 8081;

    host_ = cleanHost;
    port_ = cleanPort;
    mediaPort_ = cleanMedia;

    QSettings s;
    s.setValue("net/host", host_);
    s.setValue("net/port", static_cast<int>(port_));
    s.setValue("net/media_port", static_cast<int>(mediaPort_));

    emit serverEndpointChanged();
    connectToServer(host_, port_);
}

void ChatClient::tryReconnect() {
    if (socket_->state() == QAbstractSocket::UnconnectedState) {
        socket_->connectToHost(host_, port_);
    }
}

void ChatClient::onErrorOccurred() {
    if (port_ != 0 && socket_->state() == QAbstractSocket::UnconnectedState) {
        reconnectTimer_->start();
    }
}

void ChatClient::sendOp(const QString& op, const QJsonObject& data) {
    if (socket_->state() != QAbstractSocket::ConnectedState) return;
    QJsonObject env;
    env["op"]   = op;
    env["data"] = data;

    QJsonDocument doc(env);
    QString line = QString::fromUtf8(doc.toJson(QJsonDocument::Compact)) + "\n";
    socket_->write(line.toUtf8());
}

void ChatClient::registerUser(const QString& username,
                              const QString& email,
                              const QString& password,
                              const QString& displayName) {
    lastUser_ = username;
    lastPass_ = password;
    manualLogout_ = false;
    QJsonObject data;
    data["username"]     = username;
    data["email"]        = email;
    data["password"]     = password;
    data["display_name"] = displayName;
    sendOp("auth.register", data);
}

void ChatClient::login(const QString& username, const QString& password) {
    lastUser_ = username;
    lastPass_ = password;
    manualLogout_ = false;
    QJsonObject data;
    data["username"] = username;
    data["password"] = password;
    sendOp("auth.login", data);
}

void ChatClient::logout() {
    QSettings s;
    s.remove("auth/username");
    s.remove("auth/password");
    lastUser_.clear();
    lastPass_.clear();
    manualLogout_ = true;
    currentChannelId_ = 0;
    emit loggedOut();
    socket_->abort();
    if (port_ != 0)
        reconnectTimer_->start();
}

bool ChatClient::hasSavedCredentials() const {
    return !lastUser_.isEmpty();
}

void ChatClient::sendMessage(const QString& content, int replyToId,
                             const QVariantList& attachments) {
    if (currentChannelId_ == 0) return;
    QJsonObject data;
    data["channel_id"] = currentChannelId_;
    data["content"]    = content;
    if (replyToId != 0)
        data["reply_to_id"] = replyToId;
    if (!attachments.isEmpty())
        data["attachments"] = QJsonArray::fromVariantList(attachments);
    sendOp("message.create", data);
}

QString ChatClient::chooseFile() {
    return QFileDialog::getOpenFileName(
        nullptr, tr("Choose a file"), QString(),
        tr("All files (*);;Images (*.png *.jpg *.jpeg *.gif *.webp);;Audio (*.mp3 *.wav *.ogg *.m4a)"));
}

QString ChatClient::chooseImageFile() {
    return QFileDialog::getOpenFileName(
        nullptr, tr("Choose an image"), QString(),
        tr("Images (*.png *.jpg *.jpeg *.gif *.webp)"));
}

void ChatClient::copyToClipboard(const QString& text) {
    if (auto* cb = QGuiApplication::clipboard()) {
        cb->setText(text);
    }
}

void ChatClient::uploadAttachment(const QString& localPathOrUrl) {
    QString path = localPathOrUrl;
    if (path.startsWith("file:"))
        path = QUrl(path).toLocalFile();

    const qint64 MAX_UPLOAD = 5LL * 1024 * 1024;   // 5 MB
    if (QFileInfo(path).size() > MAX_UPLOAD) {
        emit uploadFailed(tr("File too large (max 5 MB)"));
        return;
    }

    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        emit uploadFailed(tr("Cannot open file: ") + path);
        return;
    }
    const QByteArray bytes = file.readAll();
    file.close();

    const QString suffix = QFileInfo(path).suffix().toLower();
    QString contentType, kind;
    if      (suffix == "png")                     { contentType = "image/png";  kind = "image"; }
    else if (suffix == "jpg" || suffix == "jpeg") { contentType = "image/jpeg"; kind = "image"; }
    else if (suffix == "gif")                     { contentType = "image/gif";  kind = "gif"; }
    else if (suffix == "webp")                    { contentType = "image/webp"; kind = "image"; }
    else if (suffix == "mp3")                     { contentType = "audio/mpeg"; kind = "audio"; }
    else if (suffix == "wav")                     { contentType = "audio/wav";  kind = "audio"; }
    else if (suffix == "ogg" || suffix == "oga")  { contentType = "audio/ogg";  kind = "audio"; }
    else if (suffix == "m4a" || suffix == "aac")  { contentType = "audio/mp4";  kind = "audio"; }
    else {
        contentType = "application/octet-stream";
        kind = "file";
    }

    const QString filename = QFileInfo(path).fileName();
    const int     fileSize = static_cast<int>(bytes.size());

    QNetworkRequest req(QUrl(mediaBaseUrl() + "/upload"));
    req.setHeader(QNetworkRequest::ContentTypeHeader, contentType);
    req.setRawHeader("X-Filename", filename.toUtf8());

    QNetworkReply* reply = netManager_->post(req, bytes);
    connect(reply, &QNetworkReply::finished, this, [this, reply, kind, filename, fileSize]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            emit uploadFailed(reply->errorString());
            return;
        }
        const QJsonObject obj =
            QJsonDocument::fromJson(reply->readAll()).object();
        const QString url = obj.value("url").toString();
        if (url.isEmpty()) {
            emit uploadFailed(tr("Upload: empty url in response"));
            return;
        }
        emit attachmentUploaded(url, kind, filename, fileSize);
    });
}

void ChatClient::updateProfileAvatar(const QString& avatarUrl) {
    QJsonObject data;
    data["avatar_url"] = avatarUrl;
    sendOp("profile.update", data);
}

void ChatClient::updateProfile(const QString& displayName, const QString& bio) {
    QJsonObject data;
    data["display_name"] = displayName;
    data["bio"] = bio;
    sendOp("profile.update", data);
}

void ChatClient::updateStatus(const QString& status) {
    QJsonObject data;
    data["status"] = status;
    sendOp("status.update", data);
}

void ChatClient::requestUserProfile(int userId) {
    QJsonObject data;
    data["user_id"] = userId;
    sendOp("user.profile", data);
}

void ChatClient::editMessage(int messageId, const QString& content) {
    QJsonObject data;
    data["message_id"] = messageId;
    data["content"]    = content;
    sendOp("message.update", data);
}

void ChatClient::deleteMessage(int messageId) {
    QJsonObject data;
    data["message_id"] = messageId;
    sendOp("message.delete", data);
}

void ChatClient::toggleReaction(int messageId, const QString& emoji) {
    QJsonObject data;
    data["message_id"] = messageId;
    data["emoji"]      = emoji;
    sendOp("reaction.toggle", data);
}

void ChatClient::searchGifs(const QString& query) {
    QString url = mediaBaseUrl() + "/gif_search?q=" +
                  QString::fromUtf8(QUrl::toPercentEncoding(query));
    QNetworkReply* reply = netManager_->get(QNetworkRequest(QUrl(url)));
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) return;
        const QJsonArray arr = QJsonDocument::fromJson(reply->readAll()).array();
        QVariantList list;
        for (const auto& v : arr) {
            const QJsonObject o = v.toObject();
            QVariantMap m;
            m["url"]     = o.value("url").toString();
            m["preview"] = o.value("preview").toString();
            m["width"]   = o.value("width").toInt();
            m["height"]  = o.value("height").toInt();
            list.append(m);
        }
        emit gifResults(list);
    });
}

void ChatClient::fetchCustomEmojis(int serverId) {
    QNetworkRequest req(QUrl(mediaBaseUrl() + "/emojis?server_id=" +
                             QString::number(serverId)));
    QNetworkReply* reply = netManager_->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) return;
        const QJsonArray arr = QJsonDocument::fromJson(reply->readAll()).array();
        QVariantList list;
        for (const auto& v : arr) {
            const QJsonObject o = v.toObject();
            QVariantMap m;
            m["shortcode"] = o.value("shortcode").toString();
            m["url"]       = o.value("url").toString();
            list.append(m);
        }
        emit customEmojisReceived(list);
    });
}

void ChatClient::uploadCustomEmoji(int serverId, const QString& shortcode,
                                   const QString& localPathOrUrl) {
    QString path = localPathOrUrl;
    if (path.startsWith("file:"))
        path = QUrl(path).toLocalFile();

    const qint64 MAX_EMOJI = 256 * 1024;
    if (QFileInfo(path).size() > MAX_EMOJI) {
        emit uploadFailed(tr("Emoji too large (max 256 KB)"));
        return;
    }

    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        emit uploadFailed(tr("Cannot open file: ") + path);
        return;
    }
    const QByteArray bytes = file.readAll();
    file.close();

    const QString suffix = QFileInfo(path).suffix().toLower();
    QString contentType = "image/png";
    if (suffix == "jpg" || suffix == "jpeg") contentType = "image/jpeg";
    else if (suffix == "gif")                contentType = "image/gif";
    else if (suffix == "webp")               contentType = "image/webp";

    QNetworkRequest req(QUrl(mediaBaseUrl() + "/upload_emoji"));
    req.setHeader(QNetworkRequest::ContentTypeHeader, contentType);
    req.setRawHeader("X-Emoji-Shortcode", shortcode.toUtf8());
    req.setRawHeader("X-Server-Id", QByteArray::number(serverId));

    QNetworkReply* reply = netManager_->post(req, bytes);
    connect(reply, &QNetworkReply::finished, this, [this, reply, serverId, shortcode]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            emit uploadFailed(reply->errorString());
            return;
        }
        const QJsonObject obj = QJsonDocument::fromJson(reply->readAll()).object();
        emit customEmojiUploaded(shortcode, obj.value("url").toString());
        fetchCustomEmojis(serverId);
    });
}

void ChatClient::createServer(const QString& name) {
    QJsonObject data;
    data["name"] = name;
    sendOp("server.create", data);
}

void ChatClient::joinServer(int serverId) {
    QJsonObject data;
    data["server_id"] = serverId;
    sendOp("server.join", data);
}

void ChatClient::leaveServer(int serverId) {
    QJsonObject data;
    data["server_id"] = serverId;
    sendOp("server.leave", data);
}

void ChatClient::renameServer(int serverId, const QString& name) {
    QJsonObject data;
    data["server_id"] = serverId;
    data["name"]      = name;
    sendOp("server.rename", data);
}

void ChatClient::createChannel(int serverId, const QString& name) {
    QJsonObject data;
    data["server_id"] = serverId;
    data["name"]      = name;
    sendOp("channel.create", data);
}

void ChatClient::renameChannel(int channelId, const QString& name) {
    QJsonObject data;
    data["channel_id"] = channelId;
    data["name"]       = name;
    sendOp("channel.rename", data);
}

void ChatClient::deleteServer(int serverId) {
    QJsonObject data; data["server_id"] = serverId;
    sendOp("server.delete", data);
}

void ChatClient::deleteChannel(int channelId) {
    QJsonObject data; data["channel_id"] = channelId;
    sendOp("channel.delete", data);
}

void ChatClient::selectChannel(int channelId) {
    currentChannelId_ = channelId;
    QJsonObject data;
    data["channel_id"] = channelId;
    sendOp("channel.select", data);
}

void ChatClient::requestOlderHistory(int channelId, int beforeId) {
    if (channelId == 0 || beforeId <= 0) return;
    QJsonObject data;
    data["channel_id"] = channelId;
    data["before_id"]  = beforeId;
    sendOp("channel.history_more", data);
}

void ChatClient::markChannelRead(int channelId, int lastMsgId) {
    QJsonObject data;
    data["channel_id"]       = channelId;
    data["last_read_msg_id"] = lastMsgId;
    sendOp("channel.read", data);
}

void ChatClient::sendTyping(int channelId) {
    if (channelId == 0) return;
    if (lastTypingChannel_ == channelId && typingThrottle_.isValid()
        && typingThrottle_.elapsed() < 2500) {
        return;
    }
    lastTypingChannel_ = channelId;
    typingThrottle_.restart();
    QJsonObject data;
    data["channel_id"] = channelId;
    sendOp("typing.start", data);
}

void ChatClient::sendFriendRequest(const QString& username) {
    QJsonObject data; data["username"] = username;
    sendOp("friend.request", data);
}
void ChatClient::acceptFriend(int userId) {
    QJsonObject data; data["user_id"] = userId;
    sendOp("friend.accept", data);
}
void ChatClient::removeFriend(int userId) {
    QJsonObject data; data["user_id"] = userId;
    sendOp("friend.remove", data);
}
void ChatClient::requestFriends() {
    sendOp("friend.list", QJsonObject());
}
void ChatClient::openDm(int userId) {
    QJsonObject data; data["user_id"] = userId;
    sendOp("dm.open", data);
}
void ChatClient::requestDmList() {
    sendOp("dm.list", QJsonObject());
}

void ChatClient::searchMessages(const QString& query, const QString& scope,
                                int scopeId, int beforeId) {
    QJsonObject data;
    data["query"] = query;
    data["scope"] = scope;
    if (scopeId != 0)  data["scope_id"]  = scopeId;
    if (beforeId != 0) data["before_id"] = beforeId;
    sendOp("search.messages", data);
}
void ChatClient::pinMessage(int channelId, int messageId) {
    QJsonObject data; data["channel_id"] = channelId; data["message_id"] = messageId;
    sendOp("message.pin", data);
}
void ChatClient::unpinMessage(int channelId, int messageId) {
    QJsonObject data; data["channel_id"] = channelId; data["message_id"] = messageId;
    sendOp("message.unpin", data);
}
void ChatClient::requestPins(int channelId) {
    QJsonObject data; data["channel_id"] = channelId;
    sendOp("pins.list", data);
}
void ChatClient::requestMembers(int serverId) {
    QJsonObject data; data["server_id"] = serverId;
    sendOp("members.list", data);
}
void ChatClient::requestPresence(int serverId) {
    QJsonObject data; data["server_id"] = serverId;
    sendOp("presence.list", data);
}
void ChatClient::forwardMessage(int messageId, int targetChannelId) {
    QJsonObject data;
    data["message_id"]        = messageId;
    data["target_channel_id"] = targetChannelId;
    sendOp("message.forward", data);
}

void ChatClient::onConnected() {
    reconnectTimer_->stop();
    emit connected();
    emit connectionStateChanged();
    if (!manualLogout_ && !lastUser_.isEmpty()) {
        QJsonObject data;
        data["username"] = lastUser_;
        data["password"] = lastPass_;
        sendOp("auth.login", data);
    }
}

void ChatClient::onDisconnected() {
    emit disconnected();
    emit connectionStateChanged();
    if (port_ != 0) {
        reconnectTimer_->start();
    }
}

void ChatClient::onReadyRead() {
    while (socket_->canReadLine()) {
        QByteArray line = socket_->readLine();

        QJsonParseError err{};
        QJsonDocument doc = QJsonDocument::fromJson(line, &err);
        if (err.error != QJsonParseError::NoError || !doc.isObject())
            continue;

        QJsonObject env  = doc.object();
        QString     op   = env["op"].toString();
        QJsonObject data = env["data"].toObject();

        if (op == "auth.ok") {
            QSettings s;
            s.setValue("auth/username", lastUser_);
            s.setValue("auth/password", lastPass_);
            emit authOk(data["user_id"].toInt(),
                        data["username"].toString(),
                        data["display_name"].toString(),
                        data["avatar_url"].toString(),
                        data["bio"].toString());
            QString st = data["status"].toString();
            emit statusUpdated(st.isEmpty() ? QStringLiteral("online") : st);
        } else if (op == "auth.error") {
            QSettings s;
            s.remove("auth/username");
            s.remove("auth/password");
            lastUser_.clear();
            lastPass_.clear();
            manualLogout_ = true;
            emit authError(data["reason"].toString());
        } else if (op == "status.ok") {
            emit statusUpdated(data["status"].toString());
        } else if (op == "ready") {
            emit serversReceived(data["servers"].toArray());
        } else if (op == "channel.history") {
            emit channelHistory(data["channel_id"].toInt(),
                                data["messages"].toArray(),
                                data["has_more"].toBool(false));
        } else if (op == "channel.history_more") {
            emit olderHistoryReceived(data["channel_id"].toInt(),
                                      data["messages"].toArray(),
                                      data["has_more"].toBool(false));
        } else if (op == "message.create") {
            emit messageReceived(data);
        } else if (op == "message.update") {
            emit messageUpdated(data["id"].toInt(),
                                data["content"].toString(),
                                static_cast<qint64>(data["edited_at"].toDouble()));
        } else if (op == "message.delete") {
            emit messageDeleted(data["id"].toInt());
        } else if (op == "reaction.update") {
            QVariantList list;
            const QJsonArray arr = data["reactions"].toArray();
            for (const auto& v : arr) {
                const QJsonObject o = v.toObject();
                QVariantMap m;
                m["emoji"] = o["emoji"].toString();
                m["count"] = o["count"].toInt();
                list.append(m);
            }
            emit reactionUpdated(data["message_id"].toInt(), list);
        } else if (op == "profile.ok") {
            emit profileUpdated(data["avatar_url"].toString(),
                                data["display_name"].toString(),
                                data["bio"].toString());
        } else if (op == "user.profile") {
            emit userProfileReceived(data["user_id"].toInt(),
                                     data["username"].toString(),
                                     data["display_name"].toString(),
                                     data["avatar_url"].toString(),
                                     data["bio"].toString(),
                                     data["status"].toString());
        } else if (op == "unread.state") {
            QVariantList list;
            const QJsonArray arr = data["channels"].toArray();
            for (const auto& v : arr) {
                const QJsonObject o = v.toObject();
                QVariantMap m;
                m["channel_id"] = o["channel_id"].toInt();
                m["unread"]     = o["unread"].toInt();
                m["mentions"]   = o["mentions"].toInt();
                list.append(m);
            }
            emit unreadState(list);
        } else if (op == "channel.activity") {
            emit channelActivity(data["channel_id"].toInt());
        } else if (op == "mention.ping") {
            emit mentionPinged(data["channel_id"].toInt(),
                               data["server_id"].toInt(),
                               data["message_id"].toInt(),
                               data["author_name"].toString());
        } else if (op == "typing.start") {
            emit userTyping(data["channel_id"].toInt(),
                            data["user_id"].toInt(),
                            data["username"].toString());
        } else if (op == "friend.list") {
            QVariantList list;
            const QJsonArray arr = data["friends"].toArray();
            for (const auto& v : arr) {
                const QJsonObject o = v.toObject();
                QVariantMap m;
                m["user_id"]      = o["user_id"].toInt();
                m["username"]     = o["username"].toString();
                m["display_name"] = o["display_name"].toString();
                m["avatar_url"]   = o["avatar_url"].toString();
                m["status"]       = o["status"].toString();
                m["incoming"]     = o["incoming"].toBool();
                list.append(m);
            }
            emit friendsReceived(list);
        } else if (op == "dm.list") {
            QVariantList list;
            const QJsonArray arr = data["dms"].toArray();
            for (const auto& v : arr) {
                const QJsonObject o = v.toObject();
                QVariantMap m;
                m["channel_id"]   = o["channel_id"].toInt();
                m["user_id"]      = o["user_id"].toInt();
                m["username"]     = o["username"].toString();
                m["display_name"] = o["display_name"].toString();
                m["avatar_url"]   = o["avatar_url"].toString();
                list.append(m);
            }
            emit dmListReceived(list);
        } else if (op == "dm.opened") {
            const QJsonObject ou = data["other_user"].toObject();
            QVariantMap m;
            m["user_id"]      = ou["user_id"].toInt();
            m["username"]     = ou["username"].toString();
            m["display_name"] = ou["display_name"].toString();
            m["avatar_url"]   = ou["avatar_url"].toString();
            emit dmOpened(data["channel_id"].toInt(), m);
        } else if (op == "search.results") {
            QVariantList list;
            const QJsonArray arr = data["results"].toArray();
            for (const auto& v : arr) {
                const QJsonObject o = v.toObject();
                QVariantMap m;
                m["id"]           = o["id"].toInt();
                m["channel_id"]   = o["channel_id"].toInt();
                m["server_id"]    = o["server_id"].toInt();
                m["channel_name"] = o["channel_name"].toString();
                m["author_name"]  = o["author_name"].toString();
                m["content"]      = o["content"].toString();
                m["created_at"]   = static_cast<qint64>(o["created_at"].toDouble());
                list.append(m);
            }
            emit searchResults(data["query"].toString(), list, data["has_more"].toBool());
        } else if (op == "pins.list") {
            emit pinsReceived(data["channel_id"].toInt(), data["pins"].toArray());
        } else if (op == "pins.changed") {
            emit pinsChanged(data["channel_id"].toInt());
        } else if (op == "members.list") {
            QVariantList list;
            const QJsonArray arr = data["members"].toArray();
            for (const auto& v : arr) {
                const QJsonObject o = v.toObject();
                QVariantMap m;
                m["user_id"]      = o["user_id"].toInt();
                m["username"]     = o["username"].toString();
                m["display_name"] = o["display_name"].toString();
                m["avatar_url"]   = o["avatar_url"].toString();
                m["bio"]          = o["bio"].toString();
                m["status"]       = o["status"].toString();
                list.append(m);
            }
            emit membersReceived(data["server_id"].toInt(), list);
        } else if (op == "presence.list") {
            QVariantList list;
            const QJsonArray arr = data["members"].toArray();
            for (const auto& v : arr) {
                const QJsonObject o = v.toObject();
                QVariantMap m;
                m["user_id"]      = o["user_id"].toInt();
                m["username"]     = o["username"].toString();
                m["display_name"] = o["display_name"].toString();
                m["avatar_url"]   = o["avatar_url"].toString();
                m["bio"]          = o["bio"].toString();
                m["status"]       = o["status"].toString();
                list.append(m);
            }
            emit presenceReceived(data["server_id"].toInt(), list);
        } else if (op == "error") {
            emit errorReceived(data["reason"].toString());
        }
    }
}

qint64 ChatClient::getLocalFileSize(const QString& localPathOrUrl) {
    QString path = localPathOrUrl;
    if (path.startsWith("file:"))
        path = QUrl(path).toLocalFile();

    QFileInfo fileInfo(path);
    return fileInfo.exists() ? fileInfo.size() : 0;
}

void ChatClient::deleteCustomEmoji(int serverId, const QString& shortcode) {
    QNetworkRequest req(QUrl(mediaBaseUrl() + "/delete_emoji"));
    req.setRawHeader("X-Emoji-Shortcode", shortcode.toUtf8());
    req.setRawHeader("X-Server-Id", QByteArray::number(serverId));

    QNetworkReply* reply = netManager_->post(req, QByteArray());
    connect(reply, &QNetworkReply::finished, this, [this, reply, serverId, shortcode]() {
        reply->deleteLater();
        if (reply->error() == QNetworkReply::NoError) {
            emit customEmojiDeleted(shortcode);
            fetchCustomEmojis(serverId);
        } else {
            qWarning() << "[Client] delete emoji failed:" << reply->errorString();
        }
    });
}

void ChatClient::renameCustomEmoji(int serverId, const QString& oldShortcode,
                                   const QString& newShortcode) {
    QNetworkRequest req(QUrl(mediaBaseUrl() + "/rename_emoji"));
    req.setRawHeader("X-Emoji-Old-Shortcode", oldShortcode.toUtf8());
    req.setRawHeader("X-Emoji-New-Shortcode", newShortcode.toUtf8());
    req.setRawHeader("X-Server-Id", QByteArray::number(serverId));

    QNetworkReply* reply = netManager_->post(req, QByteArray());
    connect(reply, &QNetworkReply::finished, this,
            [this, reply, serverId, oldShortcode, newShortcode]() {
        reply->deleteLater();
        if (reply->error() == QNetworkReply::NoError) {
            emit customEmojiRenamed(oldShortcode, newShortcode);
            fetchCustomEmojis(serverId);
        } else {
            qWarning() << "[Client] rename emoji failed:" << reply->errorString();
        }
    });
}
