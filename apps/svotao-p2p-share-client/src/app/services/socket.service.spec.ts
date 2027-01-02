import { HttpClient } from '@angular/common/http';
import { TestBed } from '@angular/core/testing';
import { EnumSocketIOAppEvents } from '@svotao/interfaces';
import { of } from 'rxjs';
import { io } from 'socket.io-client';
import { SocketService } from './socket.service';
import { WebRTCService } from './webrtc.service';

jest.mock('socket.io-client', () => ({ io: jest.fn() }));

type Handler = (data?: unknown) => unknown;

class FakeSocket {
  connected = true;
  auth: Record<string, unknown> = {};
  io = { opts: { query: {} } };
  handlers = new Map<string, Handler>();
  emit = jest.fn();
  connect = jest.fn();
  disconnect = jest.fn();
  removeAllListeners = jest.fn();
  on = jest.fn((event: string, handler: Handler) => {
    this.handlers.set(event, handler);
    return this;
  });
  trigger(event: string, data?: unknown) {
    return this.handlers.get(event)?.(data);
  }
}

class Peer {
  channel = {
    readyState: 'connecting',
    close: jest.fn(),
  };
  sctp = null;
  close = jest.fn();
  createDataChannel = () => this.channel;
}

describe('SocketService signaling', () => {
  let socket: FakeSocket;
  let service: SocketService;
  let webrtc: WebRTCService;
  let errors: string[];

  beforeEach(() => {
    Object.defineProperty(globalThis, 'RTCPeerConnection', {
      configurable: true,
      value: Peer,
    });
    socket = new FakeSocket();
    jest.mocked(io).mockReturnValue(socket as never);
    TestBed.configureTestingModule({
      providers: [
        {
          provide: HttpClient,
          useValue: { get: () => of({ iceServers: [] }) },
        },
        { provide: 'SOCKET_SERVER_URL', useValue: 'http://localhost:3000' },
        { provide: 'SOCKET_SECURE_CONNECTION', useValue: false },
      ],
    });
    service = TestBed.inject(SocketService);
    webrtc = TestBed.inject(WebRTCService);
    errors = [];
    webrtc.error$.subscribe((error) => errors.push(error));
    service.connect('me');
  });

  afterEach(() => {
    webrtc.close();
    jest.restoreAllMocks();
  });

  it.each([
    [
      'answers an unexpected offer with a rejection',
      null,
      EnumSocketIOAppEvents.RTCOffer,
      { offer: { type: 'offer', sdp: '' }, from: 'stranger' },
      { to: 'stranger' },
      [],
    ],
    [
      'does not echo an incoming rejection back to the peer',
      'outbound' as const,
      EnumSocketIOAppEvents.TransferRejected,
      { from: 'peer' },
      null,
      ['Peer is busy or the file is unavailable. Please retry.'],
    ],
    [
      'fails the session when the connecting peer leaves the room',
      'inbound' as const,
      EnumSocketIOAppEvents.RoomUpdated,
      { sockets: [] },
      null,
      ['Peer disconnected. Please retry.'],
    ],
  ])('%s', async (_, direction, event, payload, rejection, expectedErrors) => {
    if (direction) {
      await webrtc.openPeerConnection({ to: 'peer', from: 'me', direction });
    }
    socket.emit.mockClear();
    await socket.trigger(event, payload);
    if (rejection) {
      expect(socket.emit).toHaveBeenCalledWith(
        EnumSocketIOAppEvents.TransferRejected,
        rejection,
      );
    } else {
      expect(socket.emit).not.toHaveBeenCalledWith(
        EnumSocketIOAppEvents.TransferRejected,
        expect.anything(),
      );
    }
    expect(errors).toEqual(expectedErrors);
    expect(webrtc.busy).toBe(false);
  });
});
