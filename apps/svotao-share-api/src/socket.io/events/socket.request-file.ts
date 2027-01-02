import { canSignal } from './signaling';
import { EnumSocketIOAppEvents } from '@svotao/interfaces';
import { Server, Socket } from 'socket.io';
import { ContextualizedFloorManager } from '..';

const isNamedPeer = (peer: unknown): peer is string =>
  typeof peer === 'string' && peer.length > 0 && peer.length <= 256;

const rejectTransfer = (socket: Socket, peer: string) =>
  socket.emit(EnumSocketIOAppEvents.TransferRejected, { from: peer });

export const socketRequestFileEvent = (
  io: Server,
  socket: Socket,
  floorManager: ContextualizedFloorManager,
) => {
  return socket.on(
    EnumSocketIOAppEvents.RequestFile,
    (data: { peer: string }) => {
      if (!canSignal(socket, floorManager, data?.peer)) {
        if (isNamedPeer(data?.peer)) rejectTransfer(socket, data.peer);
        return;
      }
      const id = floorManager.getSocketHeaders(socket).agent.id;
      const room = floorManager.getSocketRoom(socket);
      const peerData = room?.socketsData[data.peer];

      if (
        !peerData?.file?.name?.length ||
        !Number.isSafeInteger(peerData.file.size) ||
        peerData.file.size < 0
      ) {
        rejectTransfer(socket, data.peer);
        return;
      }

      socket.to(data.peer).emit(EnumSocketIOAppEvents.RequestFile, {
        target: id,
        file: peerData.file,
      });
    },
  );
};
