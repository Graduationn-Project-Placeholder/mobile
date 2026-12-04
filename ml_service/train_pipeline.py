"""
Layer 2 1D CNN Architecture & Reference Training Harness (SYNTHETIC RANDOM TENSORS ONLY — NOT TRAINED WEIGHTS):
1. Pre-train single-channel (active_power_w) 1D CNN on public dataset windows.
2. Replace first Conv1d with 2-channel (active_power_w, power_factor) layer and fine-tune on 1 Hz home recordings.
"""
import torch
import torch.nn as nn
from torch.utils.data import TensorDataset, DataLoader


class NILM1DCNN(nn.Module):
    def __init__(self, in_channels: int = 1, num_appliances: int = 5):
        super().__init__()
        self.conv1 = nn.Conv1d(in_channels, 16, kernel_size=7, padding=3)
        self.relu1 = nn.ReLU()
        self.conv2 = nn.Conv1d(16, 32, kernel_size=5, padding=2)
        self.relu2 = nn.ReLU()
        self.pool = nn.AdaptiveAvgPool1d(1)
        self.fc = nn.Linear(32, num_appliances * 2)
        self.num_appliances = num_appliances

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        x = self.relu1(self.conv1(x))
        x = self.relu2(self.conv2(x))
        x = self.pool(x).flatten(1)
        return self.fc(x).view(-1, self.num_appliances, 2)

    def upgrade_to_two_channels(self):
        old_w = self.conv1.weight.data
        new_conv = nn.Conv1d(2, 16, kernel_size=7, padding=3)
        with torch.no_grad():
            new_conv.weight[:, 0, :] = old_w[:, 0, :]
            new_conv.weight[:, 1, :] = old_w[:, 0, :] * 0.1
            new_conv.bias.copy_(self.conv1.bias)
        self.conv1 = new_conv


def train_epoch(model: nn.Module, loader: DataLoader, opt: torch.optim.Optimizer, loss_fn: nn.Module) -> float:
    model.train()
    total = 0.0
    for bx, by in loader:
        opt.zero_grad()
        out = model(bx)
        loss = loss_fn(out.permute(0, 2, 1), by)
        loss.backward()
        opt.step()
        total += loss.item()
    return total / max(1, len(loader))


if __name__ == "__main__":
    # Unlabeled synthetic dummy tensors for structural/forward-pass verification only (produces untrained weights)
    model = NILM1DCNN(in_channels=1, num_appliances=5)
    x_pub = torch.randn(64, 1, 599)
    y_pub = torch.randint(0, 2, (64, 5))
    opt = torch.optim.Adam(model.parameters(), lr=1e-3)
    loss_fn = nn.CrossEntropyLoss()
    train_epoch(model, DataLoader(TensorDataset(x_pub, y_pub), batch_size=16), opt, loss_fn)

    # Architecture swap for 1 Hz (P, PF) fine-tuning
    model.upgrade_to_two_channels()
    x_home = torch.randn(32, 2, 599)
    y_home = torch.randint(0, 2, (32, 5))
    opt_ft = torch.optim.Adam(model.parameters(), lr=3e-4)
    train_epoch(model, DataLoader(TensorDataset(x_home, y_home), batch_size=16), opt_ft, loss_fn)
    torch.save(model.state_dict(), "nilm_2ch_1hz.pt")
