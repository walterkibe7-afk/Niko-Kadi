import { WebSocketServer } from 'ws';
import { createServer } from 'http';

const PORT = process.env.PORT || 3000;
const RELAY_PATH = '/ws/kadi';

const rooms = new Map();
const connections = new Map();

function generateRoomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    let code = '';
    for (let i = 0; i < 6; i++) {
        code += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    return code;
}

function broadcast(roomCode, message, excludeWs = null) {
    const room = rooms.get(roomCode);
    if (!room) return;
    
    const data = JSON.stringify(message);
    for (const [ws, clientId] of room.clients) {
        if (ws !== excludeWs && ws.readyState === 1) {
            ws.send(data);
        }
    }
}

function send(ws, message) {
    if (ws.readyState === 1) {
        ws.send(JSON.stringify(message));
    }
}

const wss = new WebSocketServer({ noServer: true });

wss.on('connection', (ws, req) => {
    const clientId = Math.random().toString(36).substr(2, 9);
    let currentRoomCode = null;
    let isHost = false;
    
    console.log(`Client connected: ${clientId}`);
    
    ws.on('message', (data) => {
        let msg;
        try {
            msg = JSON.parse(data.toString());
        } catch (e) {
            console.error('Invalid JSON:', e);
            return;
        }
        
        switch (msg.type) {
            case 'create_room': {
                const roomCode = generateRoomCode();
                currentRoomCode = roomCode;
                isHost = true;
                
                const room = {
                    code: roomCode,
                    hostId: msg.user_id,
                    hostName: msg.display_name,
                    clients: new Map([[ws, clientId]]),
                    state: 'waiting',
                    seats: [{
                        user_id: msg.user_id,
                        display_name: msg.display_name,
                        kind: 'host',
                        ready: true,
                        seat_index: 0
                    }],
                    mode_id: 'classic_2p',
                    max_players: 2,
                    created_at: Date.now()
                };
                
                rooms.set(roomCode, room);
                connections.set(ws, { roomCode, clientId, isHost: true });
                
                send(ws, {
                    type: 'room_created',
                    room_code: roomCode,
                    room: serializeRoom(room)
                });
                break;
            }
            
            case 'join_room': {
                const room = rooms.get(msg.room_code);
                if (!room) {
                    send(ws, { type: 'error', message: 'Room not found' });
                    return;
                }
                
                if (room.clients.size >= room.max_players) {
                    send(ws, { type: 'error', message: 'Room is full' });
                    return;
                }
                
                currentRoomCode = msg.room_code;
                isHost = false;
                
                const seatIndex = room.seats.length;
                room.seats.push({
                    user_id: msg.user_id,
                    display_name: msg.display_name,
                    kind: 'joined',
                    ready: false,
                    seat_index: seatIndex
                });
                
                room.clients.set(ws, clientId);
                connections.set(ws, { roomCode: msg.room_code, clientId, isHost: false });
                
                send(ws, {
                    type: 'room_state',
                    state: serializeRoom(room)
                });
                
                broadcast(msg.room_code, {
                    type: 'seat_update',
                    seat_index: seatIndex,
                    user_id: msg.user_id,
                    display_name: msg.display_name,
                    kind: 1,
                    ready: false
                }, ws);
                break;
            }
            
            case 'seat_update': {
                const conn = connections.get(ws);
                if (!conn || !conn.isHost) {
                    send(ws, { type: 'error', message: 'Only host can update seats' });
                    return;
                }
                
                const room = rooms.get(conn.roomCode);
                if (!room) return;
                
                const seat = room.seats.find(s => s.seat_index === msg.seat_index);
                if (seat) {
                    seat.user_id = msg.user_id;
                    seat.display_name = msg.display_name;
                    seat.kind = msg.kind;
                    seat.ready = msg.ready;
                }
                
                broadcast(conn.roomCode, {
                    type: 'seat_update',
                    seat_index: msg.seat_index,
                    user_id: msg.user_id,
                    display_name: msg.display_name,
                    kind: msg.kind,
                    ready: msg.ready
                });
                break;
            }
            
            case 'start_match': {
                const conn = connections.get(ws);
                if (!conn || !conn.isHost) {
                    send(ws, { type: 'error', message: 'Only host can start match' });
                    return;
                }
                
                const room = rooms.get(conn.roomCode);
                if (!room) return;
                
                room.state = 'in_game';
                
                broadcast(conn.roomCode, {
                    type: 'start_match',
                    setup: msg.setup
                });
                break;
            }
            
            case 'snapshot': {
                const conn = connections.get(ws);
                if (!conn || !conn.isHost) {
                    return;
                }
                
                broadcast(conn.roomCode, {
                    type: 'snapshot',
                    snapshot: msg.snapshot
                }, ws);
                break;
            }
            
            case 'client_action': {
                const conn = connections.get(ws);
                if (!conn || conn.isHost) {
                    return;
                }
                
                const room = rooms.get(conn.roomCode);
                if (!room) return;
                
                const hostWs = [...room.clients.entries()].find(([_, id]) => id === room.hostId)?.[0];
                if (hostWs) {
                    send(hostWs, {
                        type: 'client_action',
                        user_id: msg.user_id,
                        action: msg.action,
                        payload: msg.payload
                    });
                }
                break;
            }
            
            case 'action_result': {
                const conn = connections.get(ws);
                if (!conn || !conn.isHost) {
                    return;
                }
                
                broadcast(conn.roomCode, {
                    type: 'action_result',
                    result: msg.result
                });
                break;
            }
            
            case 'rematch': {
                const conn = connections.get(ws);
                if (!conn) return;
                
                const room = rooms.get(conn.roomCode);
                if (!room) return;
                
                broadcast(conn.roomCode, {
                    type: 'rematch_offered',
                    by_user_id: msg.user_id
                }, ws);
                break;
            }
            
            case 'return_to_lobby': {
                const conn = connections.get(ws);
                if (!conn) return;
                
                const room = rooms.get(conn.roomCode);
                if (!room) return;
                
                room.state = 'waiting';
                for (const seat of room.seats) {
                    if (seat.kind !== 'host') {
                        seat.ready = false;
                    }
                }
                
                broadcast(conn.roomCode, {
                    type: 'return_to_lobby'
                });
                break;
            }
        }
    });
    
    ws.on('close', () => {
        const conn = connections.get(ws);
        if (conn) {
            const room = rooms.get(conn.roomCode);
            if (room) {
                room.clients.delete(ws);
                
                if (conn.isHost) {
                    broadcast(conn.roomCode, { type: 'return_to_lobby' });
                    rooms.delete(conn.roomCode);
                } else {
                    const seatIndex = room.seats.findIndex(s => s.user_id === conn.clientId);
                    if (seatIndex !== -1) {
                        room.seats.splice(seatIndex, 1);
                        for (let i = 0; i < room.seats.length; i++) {
                            room.seats[i].seat_index = i;
                        }
                        broadcast(conn.roomCode, {
                            type: 'seat_update',
                            seat_index: seatIndex,
                            user_id: '',
                            display_name: '',
                            kind: 0,
                            ready: false
                        });
                    }
                }
            }
            connections.delete(ws);
        }
        console.log(`Client disconnected: ${clientId}`);
    });
    
    ws.on('error', (err) => {
        console.error(`WebSocket error for ${clientId}:`, err);
    });
});

function serializeRoom(room) {
    return {
        code: room.code,
        hostId: room.hostId,
        hostName: room.hostName,
        state: room.state,
        seats: room.seats.map(s => ({
            user_id: s.user_id,
            display_name: s.display_name,
            kind: s.kind,
            ready: s.ready,
            seat_index: s.seat_index
        })),
        mode_id: room.mode_id,
        max_players: room.max_players
    };
}

const server = createServer((req, res) => {
    if (req.url === '/health') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ status: 'ok', rooms: rooms.size }));
    } else {
        res.writeHead(404);
        res.end('Not found');
    }
});

server.on('upgrade', (req, socket, head) => {
    if (req.url?.startsWith(RELAY_PATH)) {
        wss.handleUpgrade(req, socket, head, (ws) => {
            wss.emit('connection', ws, req);
        });
    } else {
        socket.destroy();
    }
});

server.listen(PORT, () => {
    console.log(`Kadi Relay Server running on port ${PORT}`);
    console.log(`WebSocket endpoint: ws://localhost:${PORT}${RELAY_PATH}`);
});

process.on('SIGINT', () => {
    console.log('Shutting down...');
    for (const [ws] of connections) {
        ws.close();
    }
    server.close(() => {
        process.exit(0);
    });
});