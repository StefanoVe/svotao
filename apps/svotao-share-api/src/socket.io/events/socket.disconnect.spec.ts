import { EnumSocketIOAppEvents } from '@svotao/interfaces';
import type { Server, Socket } from 'socket.io';
import { socketDisconnectEvent } from './socket.disconnect';

jest.mock('../../main', () => ({ lm: { log: jest.fn() } }));
jest.mock(
  'vecholib/interfaces',
  () => ({
    __esModule: true,
    default: {
      EnumSocketIOSystemEvents: { Disconnect: 'disconnect' },
    },
  }),
  { virtual: true },
);

describe('socket disconnect', () => {
  const agentId = 'agent-1';
  const room = { room: 'room-1', sockets: [] };
  let handlers: Record<string, () => void>;
  let emitToRoom: jest.Mock;
  let io: Server;
  let floorManager: {
    getSocketHeaders: jest.Mock;
    removeSocketFromRoom: jest.Mock;
    getRoom: jest.Mock;
  };

  beforeEach(() => {
    handlers = {};
    emitToRoom = jest.fn();
    io = {
      sockets: { adapter: { rooms: new Map<string, Set<string>>() } },
      in: jest.fn(() => ({ emit: emitToRoom })),
    } as unknown as Server;
    floorManager = {
      getSocketHeaders: jest.fn(() => ({ agent: { id: agentId } })),
      removeSocketFromRoom: jest.fn(() => room),
      getRoom: jest.fn(() => room),
    };
    const socket = {
      on: (event: string, handler: () => void) => {
        handlers[event] = handler;
      },
    } as unknown as Socket;
    socketDisconnectEvent(io, socket, floorManager as never);
  });

  it.each([
    [
      'keeps the user and emits nothing when another socket with the same agent id is live',
      true,
    ],
    [
      'removes the user and emits RoomUpdated when no socket with the agent id is live',
      false,
    ],
  ])('%s', (_, otherSocketLive) => {
    if (otherSocketLive) {
      io.sockets.adapter.rooms.set(agentId, new Set(['new-socket']));
    }

    handlers['disconnect']();

    const removals = otherSocketLive ? 0 : 1;
    expect(floorManager.removeSocketFromRoom).toHaveBeenCalledTimes(removals);
    expect(jest.mocked(io.in).mock.calls).toEqual(
      otherSocketLive ? [] : [['room-1']],
    );
    expect(emitToRoom.mock.calls).toEqual(
      otherSocketLive ? [] : [[EnumSocketIOAppEvents.RoomUpdated, room]],
    );
  });
});
