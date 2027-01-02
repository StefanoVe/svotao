import { EnumSocketIOAppEvents } from '@svotao/interfaces';
import { Server, Socket } from 'socket.io';
import VechoInterfaces, { ISocketioFloorManager } from 'vecholib/interfaces';
import { lm } from '../../main';

const hasLiveSocketForAgent = (io: Server, agentId: string): boolean =>
  (io.sockets.adapter.rooms.get(agentId)?.size ?? 0) > 0;

export const socketDisconnectEvent = (
  io: Server,
  socket: Socket,
  floorManager: ISocketioFloorManager,
) => {
  return socket.on(VechoInterfaces.EnumSocketIOSystemEvents.Disconnect, () => {
    const id = floorManager.getSocketHeaders(socket).agent.id;
    lm.log(`Socket disconnected with id ${id}`, 'warning');

    if (hasLiveSocketForAgent(io, id)) return;

    const fmRoom = floorManager.removeSocketFromRoom(socket);

    if (!fmRoom) return;

    io.in(fmRoom.room).emit(
      EnumSocketIOAppEvents.RoomUpdated,
      floorManager.getRoom(fmRoom.room),
    );
  });
};
