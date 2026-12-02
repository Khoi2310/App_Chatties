#pragma once
#include <QObject>
#include <QTcpSocket>
#include <QTimer>
#include <QElapsedTimer>
#include <QString>
#include <QJsonObject>
#include <QJsonArray>
#include <QVariantList>
#include <QNetworkAccessManager>

class ChatClient : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool isConnected READ isConnected NOTIFY connectionStateChanged)
    Q_PROPERTY(QString serverHost READ serverHost NOTIFY serverEndpointChanged)
    Q_PROPERTY(int serverPort READ serverPort NOTIFY serverEndpointChanged)
    Q_PROPERTY(int mediaPort READ mediaPort NOTIFY serverEndpointChanged)

public:
    explicit ChatClient(QObject* parent = nullptr);

    bool isConnected() const;
    QString serverHost() const { return host_; }
    int serverPort() const { return static_cast<int>(port_); }
    int mediaPort() const { return static_cast<int>(mediaPort_); }

    Q_INVOKABLE void connectToServer(const QString& host, quint16 port);
    Q_INVOKABLE void connectToConfiguredServer();
    Q_INVOKABLE void setServerEndpoint(const QString& host, int tcpPort, int mediaPort = 8081);

    // Giao thức theo "op envelope" — gọi được từ QML.
    Q_INVOKABLE void registerUser(const QString& username,
                                  const QString& email,
                                  const QString& password,
                                  const QString& displayName);
    Q_INVOKABLE void login(const QString& username, const QString& password);
    Q_INVOKABLE void logout();
    Q_INVOKABLE bool hasSavedCredentials() const;
    Q_INVOKABLE QString savedUsername() const { return lastUser_; }
    Q_INVOKABLE void sendMessage(const QString& content, int replyToId = 0,
                                 const QVariantList& attachments = {});

    // File dialogs & clipboard helpers
    Q_INVOKABLE QString chooseFile();
    Q_INVOKABLE QString chooseImageFile();
    Q_INVOKABLE void copyToClipboard(const QString& text);

    // Media HTTP
    Q_INVOKABLE void uploadAttachment(const QString& localPathOrUrl);
    Q_INVOKABLE void updateProfileAvatar(const QString& avatarUrl);
    Q_INVOKABLE void updateProfile(const QString& displayName, const QString& bio);
    Q_INVOKABLE void updateStatus(const QString& status);
    Q_INVOKABLE void requestUserProfile(int userId);
    Q_INVOKABLE void editMessage(int messageId, const QString& content);
    Q_INVOKABLE void deleteMessage(int messageId);
    Q_INVOKABLE void toggleReaction(int messageId, const QString& emoji);

    // GIF & Custom Emoji
    Q_INVOKABLE void searchGifs(const QString& query);
    Q_INVOKABLE void fetchCustomEmojis(int serverId);
    Q_INVOKABLE void uploadCustomEmoji(int serverId, const QString& shortcode,
                                       const QString& localPathOrUrl);
    Q_INVOKABLE void deleteCustomEmoji(int serverId, const QString& shortcode);
    Q_INVOKABLE void renameCustomEmoji(int serverId, const QString& oldShortcode,
                                       const QString& newShortcode);

    // Server (guild) & channel
    Q_INVOKABLE void createServer(const QString& name);
    Q_INVOKABLE void joinServer(int serverId);
    Q_INVOKABLE void leaveServer(int serverId);
    Q_INVOKABLE void renameServer(int serverId, const QString& name);
    Q_INVOKABLE void createChannel(int serverId, const QString& name);
    Q_INVOKABLE void renameChannel(int channelId, const QString& name);
    Q_INVOKABLE void deleteServer(int serverId);
    Q_INVOKABLE void deleteChannel(int channelId);
    Q_INVOKABLE void selectChannel(int channelId);
    Q_INVOKABLE void requestOlderHistory(int channelId, int beforeId);
    Q_INVOKABLE void markChannelRead(int channelId, int lastMsgId);
    Q_INVOKABLE void sendTyping(int channelId);

    // Bạn bè & DM
    Q_INVOKABLE void sendFriendRequest(const QString& username);
    Q_INVOKABLE void acceptFriend(int userId);
    Q_INVOKABLE void removeFriend(int userId);
    Q_INVOKABLE void requestFriends();
    Q_INVOKABLE void openDm(int userId);
    Q_INVOKABLE void requestDmList();

    // Tìm kiếm & ghim & thành viên
    Q_INVOKABLE void searchMessages(const QString& query, const QString& scope,
                                    int scopeId, int beforeId);
    Q_INVOKABLE void pinMessage(int channelId, int messageId);
    Q_INVOKABLE void unpinMessage(int channelId, int messageId);
    Q_INVOKABLE void requestPins(int channelId);
    Q_INVOKABLE void requestMembers(int serverId);
    Q_INVOKABLE void forwardMessage(int messageId, int targetChannelId);
    Q_INVOKABLE void requestPresence(int serverId);
    Q_INVOKABLE qint64 getLocalFileSize(const QString& localPathOrUrl);

signals:
    void connected();
    void disconnected();
    void connectionStateChanged();
    void serverEndpointChanged();
    void loggedOut();
    void authOk(int userId, QString username, QString displayName, QString avatarUrl, QString bio);
    void authError(QString reason);
    void statusUpdated(QString status);
    void serversReceived(QJsonArray servers);
    void channelHistory(int channelId, QJsonArray messages, bool hasMore);
    void olderHistoryReceived(int channelId, QJsonArray messages, bool hasMore);
    void messageReceived(QJsonObject message);
    void messageUpdated(int id, QString content, qint64 editedAt);
    void messageDeleted(int id);
    void reactionUpdated(int messageId, QVariantList reactions);
    void attachmentUploaded(QString url, QString kind, QString filename, int size);
    void customEmojisReceived(QVariantList emojis);
    void gifResults(QVariantList gifs);
    void profileUpdated(QString avatarUrl, QString displayName, QString bio);
    void userProfileReceived(int userId, QString username, QString displayName, QString avatarUrl, QString bio, QString status);
    void uploadFailed(QString reason);
    void errorReceived(QString reason);
    void customEmojiUploaded(QString shortcode, QString url);
    void customEmojiDeleted(QString shortcode);
    void customEmojiRenamed(QString oldShortcode, QString newShortcode);
    void unreadState(QVariantList channels);
    void channelActivity(int channelId);
    void mentionPinged(int channelId, int serverId, int messageId, QString authorName);
    void friendsReceived(QVariantList friends);
    void dmListReceived(QVariantList dms);
    void dmOpened(int channelId, QVariantMap otherUser);
    void searchResults(QString query, QVariantList results, bool hasMore);
    void pinsReceived(int channelId, QJsonArray pins);
    void pinsChanged(int channelId);
    void membersReceived(int serverId, QVariantList members);
    void presenceReceived(int serverId, QVariantList members);
    void userTyping(int channelId, int userId, QString username);

private slots:
    void onConnected();
    void onDisconnected();
    void onReadyRead();
    void onErrorOccurred();
    void tryReconnect();

private:
    void sendOp(const QString& op, const QJsonObject& data);
    QString mediaBaseUrl() const;

    QTcpSocket*             socket_;
    QTimer*                 reconnectTimer_;
    QNetworkAccessManager*  netManager_;
    QString                 host_ = QStringLiteral("127.0.0.1");
    quint16                 port_ = 8080;
    quint16                 mediaPort_ = 8081;
    int                     currentChannelId_ = 0;

    // Throttle typing events
    QElapsedTimer           typingThrottle_;
    int                     lastTypingChannel_ = 0;

    // Nhớ đăng nhập / tự đăng nhập lại.
    QString                 lastUser_;
    QString                 lastPass_;
    bool                    manualLogout_ = false;
};
