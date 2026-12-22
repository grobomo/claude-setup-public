# Lesson: a strict priority order between two queues starves the lower one; give it a max wait (#2105)
Topics: deploy-and-services workers

The manager's stop hook showed secretary items first and worker flags only when no item waited. A steady stream of items hid three flags for 2.5 h. Fix: if the oldest waiting flag is older than 15 min, show flags first. Also: "oldest" means the smallest timestamp, not the first row in the file; rows are appended out of time order, and the first test caught that.
